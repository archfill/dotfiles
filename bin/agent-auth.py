#!/usr/bin/env python3
"""Supply 1Password secrets to a harness without sharing its service account token."""

import argparse
import os
from pathlib import Path
import pwd
import re
import shutil
import stat
import subprocess
import sys


SERVICE = "com.archfill.agent-auth.service-account"
TOKEN_VAR = "OP_SERVICE_ACCOUNT_TOKEN"
RESERVED = {
    "PATH", "HOME", "SHELL", "ENV", "BASH_ENV", "ZDOTDIR",
    "PYTHONPATH", "PYTHONHOME", "__PYVENV_LAUNCHER__", "AGENT_AUTH_ACTIVE",
}


def find_op():
    # A project-modified PATH must not select the program receiving the token.
    if sys.platform == "darwin":
        candidates = ("/opt/homebrew/bin/op", "/usr/local/bin/op")
        missing = "1Password CLI (op) is missing from the Homebrew installation"
    else:
        candidates = (
            "/run/wrappers/bin/op", "/run/current-system/sw/bin/op",
            "/usr/bin/op", "/usr/local/bin/op",
        )
        missing = "1Password CLI (op) not found in trusted locations"
    for value in candidates:
        path = Path(value)
        try:
            mode = path.stat().st_mode
        except FileNotFoundError:
            continue
        except OSError as error:
            raise ValueError("Cannot inspect the 1Password CLI installation") from error
        if stat.S_ISREG(mode) and mode & 0o111:
            return value
    raise ValueError(missing)


def find_secret_tool(home, account):
    # Same rule as find_op: never resolve the token reader through PATH.
    for value in (
        f"/etc/profiles/per-user/{account}/bin/secret-tool",
        "/run/current-system/sw/bin/secret-tool",
        str(home / ".nix-profile/bin/secret-tool"),
        "/usr/bin/secret-tool",
    ):
        path = Path(value)
        try:
            mode = path.stat().st_mode
        except OSError:
            continue
        if stat.S_ISREG(mode) and mode & 0o111:
            return value
    raise ValueError("libsecret (secret-tool) is missing; install it to read the service account token")


def read_token(home, account):
    if sys.platform == "darwin":
        return read_token_keychain(home, account)
    return read_token_secret_service(home, account)


def validate_token(result, source):
    token = result.stdout.strip()
    if not token or any(char.isspace() for char in token):
        raise ValueError(f"{source} item contains an empty or invalid service account token")
    return token


def read_token_keychain(home, account):
    """Read only the specified login Keychain item; never print its output."""
    try:
        result = subprocess.run([
            "/usr/bin/security", "find-generic-password",
            "-a", account, "-s", SERVICE, "-w",
            str(home / "Library/Keychains/login.keychain-db"),
        ], capture_output=True, text=True, timeout=30, check=False)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError("Cannot access login Keychain; run agent-auth unlock in a terminal and check item permissions") from error
    if result.returncode != 0:
        raise ValueError("Service account item unavailable; run agent-auth unlock in a terminal, then check item access permissions")
    return validate_token(result, "Keychain")


def read_token_secret_service(home, account):
    """Read only the specified Secret Service item; never print its output or stderr."""
    tool = find_secret_tool(home, account)
    try:
        result = subprocess.run([
            tool, "lookup", "service", SERVICE, "account", account,
        ], capture_output=True, text=True, timeout=30, check=False)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError("Cannot access Secret Service; log in to the desktop session to unlock the keyring and check the item") from error
    if result.returncode != 0 or not result.stdout.strip():
        raise ValueError("Service account item unavailable; if the keyring is locked, log in or unlock it in the desktop session, then check the item exists")
    return validate_token(result, "Secret Service")


def unlock_keychain(home):
    if sys.platform != "darwin":
        raise ValueError("The Secret Service keyring is unlocked by the desktop login; agent-auth unlock is macOS only")
    # security prompts on the terminal; passwords never enter argv or Python.
    if not sys.stdin.isatty() or not sys.stderr.isatty():
        raise ValueError("Keychain unlock requires a terminal; reconnect with ssh -t and run agent-auth unlock")
    result = subprocess.run([
        "/usr/bin/security", "unlock-keychain",
        str(home / "Library/Keychains/login.keychain-db"),
    ], check=False)
    if result.returncode != 0:
        raise ValueError("Keychain unlock failed")
    print("Login Keychain unlocked; retry the harness command")


def read_refs_text(path):
    try:
        if not stat.S_ISREG(path.stat().st_mode):
            raise ValueError("env.refs must be a regular reference file, not a mounted pipe")
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        raise ValueError("Cannot read env.refs; configure a UTF-8 reference file for the service account vault") from error


def check_ref(name, value, where):
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
        raise ValueError(f"Invalid variable name{where}")
    if name in RESERVED or name.startswith(("OP_", "LD_", "DYLD_")):
        raise ValueError(f"Reserved variable{where}")
    parts = value[5:].split("/")
    if not value.startswith("op://") or len(parts) < 3 or not all(parts):
        raise ValueError(f"Expected a literal op://vault/item/field reference{where}")
    if any(part in value for part in ("$", "\"", "'")) or any(ord(char) < 32 for char in value):
        raise ValueError(f"Reference interpolation or quoting is not supported{where}")


def parse_refs(content, allow_empty=False):
    refs = {}
    for number, line in enumerate(content.splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ValueError(f"Invalid reference assignment at line {number}")
        name, value = (part.strip() for part in line.split("=", 1))
        check_ref(name, value, f" at line {number}")
        if name in refs:
            raise ValueError(f"Duplicate variable at line {number}")
        refs[name] = value
    if not refs and not allow_empty:
        raise ValueError("No secret references configured in env.refs")
    return refs


def load_refs(path):
    """Only literal op:// references are permitted, never plaintext credentials."""
    return parse_refs(read_refs_text(path))


def line_name(line):
    line = line.strip()
    if not line or line.startswith("#") or "=" not in line:
        return None
    return line.split("=", 1)[0].strip()


def write_refs(path, content):
    parse_refs(content, allow_empty=True)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    temporary = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        descriptor = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write(content)
        os.replace(temporary, path.resolve() if path.is_symlink() else path)
    finally:
        if temporary.exists():
            temporary.unlink()


def manage_refs(args, home):
    path = args.env_file or home / ".config/agent-auth/env.refs"
    if args.refs_action == "set":
        check_ref(args.name, args.reference, "")
    if path.exists():
        content = read_refs_text(path)
    elif args.refs_action == "list":
        print("agent-auth: env.refs does not exist", file=sys.stderr)
        return 0
    elif args.refs_action == "set" and path.with_name("env.refs.example").is_file():
        content = read_refs_text(path.with_name("env.refs.example"))
    else:
        content = ""
    refs = parse_refs(content, allow_empty=True)
    if args.refs_action == "list":
        if not refs:
            print("agent-auth: no references configured", file=sys.stderr)
        for name, value in refs.items():
            print(f"{name}={value}")
        return 0
    lines = content.splitlines()
    if args.refs_action == "set":
        entry = f"{args.name}={args.reference}"
        if args.name in refs:
            lines = [entry if line_name(line) == args.name else line for line in lines]
        else:
            lines.append(entry)
        write_refs(path, "\n".join(lines) + "\n")
        print(f"set {args.name}")
        return 0
    if args.name not in refs:
        print(f"agent-auth: {args.name} not set", file=sys.stderr)
        return 1
    lines = [line for line in lines if line_name(line) != args.name]
    write_refs(path, "\n".join(lines) + "\n" if lines else "")
    print(f"unset {args.name}")
    return 0


def op_environment(token, refs):
    # Don't let Connect, desktop sessions or unrelated ambient references override
    # this scoped service account. Preserve ordinary inherited environment values.
    env = {
        name: value for name, value in os.environ.items()
        if not name.startswith("OP_") and not value.startswith("op://")
    }
    env.update(refs)
    env[TOKEN_VAR] = token
    return env


def check_auth(op, token):
    try:
        result = subprocess.run(
            [op, "whoami"], env=op_environment(token, {}),
            capture_output=True, text=True, timeout=30, check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError("Service account authentication check could not complete") from error
    if result.returncode != 0:
        # Raw CLI stderr / stdout may contain sensitive context. Don't echo it.
        raise ValueError("Service account authentication failed; check token, network and permissions")
    print("1Password service account authentication is ready")


def run_harness(op, token, refs, command):
    # Running under op pipes the child's stdout/stderr, which breaks TUIs. Resolve each
    # reference with `op read` and execve the harness directly to keep the tty.
    # The service account token is used only for these reads, never passed on.
    read_env = op_environment(token, {})
    values = {}
    for name, ref in refs.items():
        try:
            result = subprocess.run(
                [op, "read", "--no-newline", ref], env=read_env,
                capture_output=True, text=True, timeout=60, check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            raise ValueError(f"Could not read the secret for {name}") from error
        if result.returncode != 0 or not result.stdout:
            # Raw CLI stderr / stdout may contain sensitive context. Don't echo it.
            raise ValueError(f"Could not read the secret for {name}; check the reference, token and network")
        values[name] = result.stdout
    # Resolve the command from the current PATH, not from the child environment.
    program = shutil.which(command[0])
    if program is None:
        raise ValueError("Harness command not found in PATH")
    env = {
        name: value for name, value in os.environ.items()
        if not name.startswith("OP_") and not value.startswith("op://")
    }
    env.update(values)
    # Avoid reacquiring credentials when explicit `run -- pi` reaches the
    # runtime's executable wrapper. This flag carries no credentials.
    env["AGENT_AUTH_ACTIVE"] = "1"
    os.execve(program, [command[0], *command[1:]], env)


def read_secret(op, token, refs, name):
    """Write one configured secret to stdout for a harness's key command.

    Harnesses such as Pi run `agent-auth read NAME` when they first need a key and
    keep the value in memory, so the key never enters an environment or a file.
    """
    if name not in refs:
        raise ValueError("Unknown secret name; add its op:// reference to env.refs")
    try:
        result = subprocess.run(
            [op, "read", "--no-newline", refs[name]], env=op_environment(token, {}),
            capture_output=True, text=True, timeout=60, check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError(f"Could not read the secret for {name}") from error
    if result.returncode != 0 or not result.stdout:
        # Raw CLI stderr / stdout may contain sensitive context. Don't echo it.
        raise ValueError(f"Could not read the secret for {name}; check the reference, token and network")
    sys.stdout.write(result.stdout)
    sys.stdout.flush()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("check", help="Check Keychain / Secret Service and service account authentication without showing secrets")
    sub.add_parser("unlock", help="Unlock login Keychain (macOS only) using a terminal password prompt (SSH: ssh -t)")
    launch = sub.add_parser("run", help="Inject configured secrets and start a harness")
    automatic = sub.add_parser("auto", help=argparse.SUPPRESS)
    automatic.add_argument("command", nargs=argparse.REMAINDER)
    launch.add_argument("--env-file", type=Path, help="Reference-only env file (default: ~/.config/agent-auth/env.refs)")
    launch.add_argument("command", nargs=argparse.REMAINDER)
    reader = sub.add_parser("read", help="Print one configured secret for a harness key command (never prompts)")
    reader.add_argument("--env-file", type=Path, help="Reference-only env file (default: ~/.config/agent-auth/env.refs)")
    reader.add_argument("name", help="Variable name in env.refs, e.g. ZAI_API_KEY")
    manager = sub.add_parser("refs", help="List, set or unset op:// references in env.refs (never touches token or op)")
    manager_sub = manager.add_subparsers(dest="refs_action", required=True)
    for action, text in (("list", "List configured references"), ("set", "Add or replace a reference"), ("unset", "Remove a reference")):
        item = manager_sub.add_parser(action, help=text)
        item.add_argument("--env-file", type=Path, help="Reference-only env file (default: ~/.config/agent-auth/env.refs)")
        if action != "list":
            item.add_argument("name", help="Variable name, e.g. ZAI_API_KEY")
        if action == "set":
            item.add_argument("reference", help="op://vault/item/field")
    args = parser.parse_args()
    if sys.platform not in ("darwin", "linux") or os.getuid() == 0:
        raise ValueError("Run as the existing user on macOS or Linux, without sudo")
    user = pwd.getpwuid(os.getuid())
    home = Path(user.pw_dir)
    if args.action == "unlock":
        unlock_keychain(home)
        return
    if args.action == "refs":
        sys.exit(manage_refs(args, home))
    refs = {}
    command = []
    if args.action in ("run", "auto"):
        command = args.command
        if command and command[0] == "--":
            command = command[1:]
        if not command:
            raise ValueError("Specify a harness command after run --")
        refs_path = getattr(args, "env_file", None) or home / ".config/agent-auth/env.refs"
        if args.action == "auto":
            informational = len(command) == 2 and command[1] in ("--version", "--help")
            if informational or os.environ.get("AGENT_AUTH_ACTIVE") == "1" or not refs_path.exists():
                os.execvp(command[0], command)
                return
        refs = load_refs(refs_path)
    elif args.action == "read":
        refs = load_refs(args.env_file or home / ".config/agent-auth/env.refs")
        if args.name not in refs:
            raise ValueError("Unknown secret name; add its op:// reference to env.refs")
    op = find_op()
    token = read_token(home, user.pw_name)
    if args.action == "check":
        check_auth(op, token)
    elif args.action == "read":
        read_secret(op, token, refs, args.name)
    else:
        run_harness(op, token, refs, command)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        print(f"agent-auth: {error}", file=sys.stderr)
        sys.exit(1)
