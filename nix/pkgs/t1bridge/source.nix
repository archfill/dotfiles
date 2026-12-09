{ fetchFromGitHub }:

rec {
  version = "0.1.12";
  src = fetchFromGitHub {
    owner = "standardagents";
    repo = "t1bridge";
    tag = "v${version}";
    hash = "sha256-GXJr+2F7vXFeOAT2lUYpVYEmtY0edBj6HCF2AvAZTHM=";
  };
}
