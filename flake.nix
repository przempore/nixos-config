{
  description = "Przemek's NixOS Flake";

  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";

    # There are many ways to reference flake inputs.
    # The most widely used is `github:owner/name/reference`,
    # which represents the GitHub repository URL + branch/commit-id/tag.
    # nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Keep Codex 0.166.0 until the newer recipe's AWS-LC build failure is fixed.
    nixpkgs-codex = {
      url = "github:NixOS/nixpkgs/f9a75f41be3a74eab55d3a7679d34ad6cc0da977";
      flake = false;
    };
    legacy-nixpkgs.url = "github:NixOS/nixpkgs/nixos-24.05";
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    catppuccin = {
      url = "github:catppuccin/nix/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      # url = "github:nix-community/home-manager/release-25.11";
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager-unstable.url = "github:nix-community/home-manager";
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    rex-attach = {
      url = "github:nivox/rex-attach";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    doom-config = {
      # url = "path:/home/przemek/Projects/doom-config";
      url = "git+ssh://git@github.com/przempore/doom-config.git?ref=main";
      flake = false;
    };
    nix-doom-emacs-unstraightened = {
      url = "github:marienz/nix-doom-emacs-unstraightened";
      inputs = {
        doomdir.follows = "doom-config";
        nixpkgs.follows = "nixpkgs-unstable";
      };
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    zen-browser.url = "github:0xc000022070/zen-browser-flake";
    deploy-rs.url = "github:serokell/deploy-rs";
    neovim.url = "github:nix-community/neovim-nightly-overlay";
    sonora.url = "github:nolight132/sonora";

    # Use local path for development, switch to GitHub URL for production
    # nvim-config.url = "path:/home/przemek/Projects/nvim-config";
    nvim-config.url = "github:przempore/nvim-config";

    # Secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    orgbrain = {
      url = "git+ssh://git@github.com/przempore/OrgBrain.git?ref=main";
    };

    aquarium-monitor = {
      url = "git+https://github.com/przempore/aquarium-monitor.git?ref=generated/ezo-ec-collector-milestones";
    };

    # HEY layer over Gmail, served on aquarium-monitor over Tailscale.
    hey-mirror = {
      url = "git+ssh://git@github.com/przempore/HEY_mirror.git?ref=main";
    };
  };

  outputs = inputs@{ self, flake-parts, nixos-hardware, deploy-rs, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      perSystem = { system, pkgs, ... }: {
        formatter = pkgs.nixpkgs-fmt;

        # Same derivation aquarium-monitor serves; build it alone with `nix build .#organice`.
        packages.organice = pkgs.callPackage ./hosts/aquarium-monitor/organice/package.nix {
          webdavUrl = "https://aquarium-monitor.tailb9a1a1.ts.net/dav";
        };

        devShells.default = pkgs.mkShell {
          buildInputs = (with pkgs; [
            # Essential tools for NixOS config management
            gnumake
            just
            git
            openssh
            rsync

            # Nix development tools (moved from global installation)
            nixpkgs-fmt
            nil # Nix LSP
            nixd
            nix-tree
            nix-output-monitor # nom (moved from global home packages)
            nh # Nix helper (moved from global home packages)

            # System utilities
            curl
            wget
            jq
            tree
            htop

            # Network tools for VM management
            netcat
            nmap
            inetutils # for telnet
          ]) ++ [
            # Deployment tools
            inputs.deploy-rs.packages.${system}.deploy-rs # for remote NixOS deployments
          ];

          shellHook = ''
            echo ""
            echo "🎯 NixOS Configuration Development Environment"
            echo "============================================="
            echo ""
            echo "Available commands:"
            echo "  make help          - Show all Makefile commands"
            echo "  make vm/setup-help - VM setup instructions"
            echo "  make switch        - Switch local NixOS config"
            echo "  make home-switch   - Switch home-manager config"
            echo "  make vm/switch     - Switch VM config (needs NIXADDR)"
            echo ""
            echo "Development tools available:"
            echo "  nixpkgs-fmt        - Format Nix files"
            echo "  nh                 - Fast NixOS rebuilds"
            echo "  nix-tree           - Explore dependency tree"
            echo "  nom                - Better nix build output"
            echo "  deploy-rs          - Remote NixOS deployments"
            echo "  nil                - Nix LSP for editors"
            echo ""
            echo "Environment variables:"
            echo "  NIXADDR: ''${NIXADDR:-not set}"
            echo "  NIXNAME: ''${NIXNAME:-dev-vm}"
            echo ""
            if command -v nh &> /dev/null; then
              echo "✅ nh (Nix helper) is available"
            fi
            echo ""
          '';
        };
      };

      flake =
        let
          system = "x86_64-linux";

          mkSystem = import ./lib/mkSystem.nix { inherit inputs; lib = inputs.nixpkgs.lib; };
          machines = import ./lib/machines.nix { inherit nixos-hardware; };
          systems = inputs.nixpkgs.lib.mapAttrs
            (machine: settings: mkSystem ({ inherit system machine; } // (builtins.removeAttrs settings [ "deployments" ])))
            machines;

          backupExt = "backup";

          addBackup = homeConfig: homeConfig // { backupFileExtension = backupExt; };
        in
        {
          # nix run '.?submodules=1#homeConfigurations.<configuration>.activationPackage' --show-trace --impure -- switch
          # using `nh`
          # nh home switch --backup-extension backup_$(date +"%Y%M%H%M%S") '.?submodules=1' -- --show-trace --impure
          homeConfigurations = inputs.nixpkgs.lib.mapAttrs
            (machine: settings: addBackup (systems.${machine}.homeConfiguration.${settings.user}))
            machines;

          # sudo nixos-rebuild switch --flake '.?submodules=1#<host_name>' --show-trace --impure
          # using nh
          # nh os switch --update '.?submodules=1' -- --impure --show-trace
          nixosConfigurations = inputs.nixpkgs.lib.mapAttrs
            (machine: _: systems.${machine}.nixosConfiguration.${machine})
            machines;

          deploy = {
            nodes = inputs.nixpkgs.lib.concatMapAttrs
              (machine: settings: inputs.nixpkgs.lib.mapAttrs
                (deploymentName: deployment: deployment // {
                  interactiveSudo = true;
                  profiles.system = {
                    user = "root";
                    inherit (deployment) sshUser;
                    path = deploy-rs.lib.${system}.activate.nixos self.nixosConfigurations.${machine};
                  };
                })
                (settings.deployments or { }))
              machines;
          };
        };
    };
}
