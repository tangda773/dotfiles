{
  description = "Home Manager configuration (kuangtatang, kuangta)";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tuios = {
      url = "github:Gaurav-Gosain/tuios";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    fff = {
      url = "github:dmtrKovalenko/fff";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, home-manager, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      mkHome =
        username:
        { gitEmail }:
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = { inherit inputs; };
          modules = [
            ./home.nix
            {
              home.username = username;
              home.homeDirectory = "/home/${username}";
              programs.git.settings.user.email = gitEmail;
            }
          ];
        };
    in
    {
      formatter.${system} = pkgs.nixfmt-tree;

      homeConfigurations = nixpkgs.lib.mapAttrs mkHome {
        kuangtatang.gitEmail = "tangda773@gmail.com";
        kuangta.gitEmail = "kuangtatang@tispace.com";
      };
    };
}
