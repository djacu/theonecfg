inputs:
let

  inherit (builtins)
    readDir
    tryEval
    ;

  inherit (inputs.nixpkgs-lib)
    lib
    ;

  inherit (lib.attrsets)
    attrNames
    attrValues
    filterAttrs
    genAttrs
    ;

  inherit (lib.filesystem)
    listFilesRecursive
    ;

  inherit (lib.fixedPoints)
    fix
    ;

  inherit (lib.lists)
    concatMap
    filter
    last
    remove
    sort
    toList
    ;

  inherit (lib.strings)
    concatStringsSep
    hasSuffix
    match
    versionOlder
    ;

  inherit (lib.trivial)
    const
    flip
    pipe
    ;

in
fix (finalLibrary: {

  /**
    Helpers for declarative configuration of media-server REST APIs
    (Sonarr/Radarr/Whisparr/Prowlarr/Jellyfin/qBittorrent/Seerr).

    Returns a function-of-pkgs because the helpers internally use
    pkgs.writeShellApplication to build curl wrappers.

    Usage in a service module:

      ```nix
      { config, lib, pkgs, theonecfg, ... }:
      let
        declarative = theonecfg.library.declarative pkgs;
      in
      lib.mkMerge [
        (declarative.mkArrApiPushService { name = "sonarr-rootfolders"; ... })
      ]
      ```
  */
  declarative =
    pkgs:
    import ./declarative-arr.nix {
      inherit lib pkgs;
    };

  /**
    Shared option types for declarative *arr / Jellyfin configuration.
    No pkgs dependency.
  */
  arrTypes = import ./arr-types.nix { inherit lib; };

  systems = {

    defaultSystems = genAttrs [
      "x86_64-linux"
      "aarch64-linux"
    ];

  };

  path = fix (finalPath: {

    /**
      Filter the contents of a directory path for directories only.

      # Inputs

      `contents`

      : 1\. The contents of a directory path.

      # Type

      ```
      filterDirectories :: AttrSet -> AttrSet
      ```

      # Examples
      :::{.example}
      ## `lib.path.filterDirectories` usage example

      ```nix
      x = {
        "default.nix" = "regular";
        djacu = "directory";
        programs = "directory";
        services = "directory";
      }
      filterDirectories x
      => {
        djacu = "directory";
        programs = "directory";
        services = "directory";
      }
      ```

      :::
    */
    filterDirectories = filterAttrs (const (fileType: fileType == "directory"));

    /**
      Get list of directories names under parent.

      # Inputs

      `path`

      : 1\. The parent path.

      # Type

      ```
      getDirectoryNames :: Path -> [String]
      ```

      # Examples
      :::{.example}
      ## `lib.path.getDirectoryNames` usage example

      ```nix
      getDirectoryNames ./homeModules
      => [
        "djacu"
        "programs"
        "services"
      ]
      ```
    */
    getDirectoryNames = flip pipe [
      finalPath.getDirectories
      attrNames
    ];

    /**
      Get attribute set of directories under parent.

      # Inputs

      `path`

      : 1\. The parent path.

      # Type

      ```
      getDirectories :: Path -> AttrSet
      ```

      # Examples
      :::{.example}
      ## `lib.path.getDirectories` usage example

      ```nix
      getDirectories ./homeModules
      => {
        djacu = "directory";
        programs = "directory";
        services = "directory";
      }
      ```
    */
    getDirectories = flip pipe [
      readDir
      finalPath.filterDirectories
    ];

    /**
      Join a parent path to one or more children.

      # Inputs

      `parent`

      : 1\. A parent path.

      `paths`

      : 2\. The paths to append.

      # Type

      ```
      joinParentToPaths :: Path -> String | [ String ] -> String
      ```

      # Examples
      :::{.example}
      ## `lib.path.joinParentToPaths` usage example

      ```nix
      joinParentToPaths ./homeModules "users"
      => /home/djacu/dev/djacu/theonecfg/homeModules/users
      joinParentToPaths ./homeModules [ "users" djacu" "module.nix" "]
      => /home/djacu/dev/djacu/theonecfg/homeModules/users/djacu/module.nix
      ```

      :::
    */
    joinParentToPaths = parent: paths: parent + ("/" + concatStringsSep "/" (toList paths));

  });

  modules = fix (finalModules: {

    /**
      Make standalone home-manager modules for each user. Each attribute in the
      output will contain shared modules and user modules specific to that
      user. Each user must have a directory at the root of users directory.
      Every file named `module.nix`, at any depth, is imported.

      # Inputs

      `parentDirectory`

      : 1\. Path to all home-manager modules.

      `usersDirName`

      : 2\. Name of the users directory.

      # Type

      ```
      mkUserModules :: AttrSet -> Path -> String -> {<homeModule>}
      ```

      # Examples
      :::{.example}
      ## `lib.modules.mkUserModules` usage example

      ```nix
      mkUserModules ./homeModules "users"
      => {
           djacu = {
             _module = { ... };
             imports = [
               "/nix/store/...-homeModules/users/djacu/module.nix"
               "/nix/store/...-homeModules/users/djacu/programs/git/module.nix"
               "/nix/store/...-homeModules/packages/admin/module.nix"
               "/nix/store/...-homeModules/programs/fish/module.nix"
             ];
           };
           ucajd = {
             _module = { ... };
             imports = [
               "/nix/store/...-homeModules/users/ucajd/module.nix"
               "/nix/store/...-homeModules/packages/admin/module.nix"
               "/nix/store/...-homeModules/programs/fish/module.nix"
             ];
           };
         }
      ```

      :::
    */
    mkUserModules =
      parentDirectory: usersDirName:
      let
        inherit (finalLibrary.path)
          joinParentToPaths
          getDirectoryNames
          ;

        usersDirectory = joinParentToPaths parentDirectory [ usersDirName ];
        usernames = getDirectoryNames usersDirectory;

        listModules = flip pipe [
          listFilesRecursive
          (filter (hasSuffix "module.nix"))
        ];

        nonUserModules = pipe parentDirectory [
          getDirectoryNames
          (remove usersDirName)
          (concatMap (
            flip pipe [
              (joinParentToPaths parentDirectory)
              listModules
            ]
          ))
        ];

      in
      genAttrs usernames (
        flip pipe [
          (joinParentToPaths usersDirectory)
          listModules
          (userModules: {
            imports = userModules ++ nonUserModules;
          })
        ]
      );

  });

  zfs = fix (finalZfs: {
    /**
      Check if the defined ZFS package for boot is unstable.

      # Inputs

      `args`

      : A set of a package set, `pkgs`, and a module configuration, `config`.

      # Type
      ```
      bootPackageIsUnstable :: AttrSet -> Bool
      ```
    */
    bootPackageIsUnstable = args: args.config.boot.zfs.package == args.pkgs.zfsUnstable;

    /**
      Check that ZFS kernel package is not broken.

      # Inputs

      `args`

      : A set of a package set, `pkgs`, and a module configuration, `config`.

      `kernelPackages`

      : A set of kernel packages.

      # Type
      ```
      kernelPackageIsNotBroken :: AttrSet -> AttrSet -> Bool
      ```
    */
    kernelPackageIsNotBroken =
      args: kernelPackages:
      let
        isUnstable = finalZfs.bootPackageIsUnstable args;
      in
      (!isUnstable && !kernelPackages.zfs.meta.broken)
      || (isUnstable && !kernelPackages.zfs_unstable.meta.broken);

    /**
      Get all linux kernel packages that are compatible with ZFS.

      # Inputs

      `args`

      : A set of a package set, `pkgs`, and a module configuration, `config`.

      # Type
      ```
      compatibleKernelPackages :: AttrSet -> AttrSet
      ```
    */
    compatibleKernelPackages =
      args:
      filterAttrs (
        name: kernelPackages:
        (match "linux_[0-9]+_[0-9]+" name) != null
        && (tryEval kernelPackages).success
        && (finalZfs.kernelPackageIsNotBroken args kernelPackages)
      ) args.pkgs.linuxKernel.packages;

    /**
      Get the latest linux kernel that is compatible with ZFS.
      Note this might jump back and forth as kernel get added or removed.

      Note: This function and the ones it calls were lifted from the following and modified.
      https://github.com/nix-community/srvos/blob/2fa72cea3d3d15b104f3c69de18316ef575bc837/nixos/mixins/latest-zfs-kernel.nix

      # Inputs

      `args`

      : A set of a package set, `pkgs`, and a module configuration, `config`.

      # Type
      ```
      latestKernelPackage :: AttrSet -> AttrSet
      ```
    */
    latestKernelPackage =
      args:
      last (
        sort (a: b: (versionOlder a.kernel.version b.kernel.version)) (
          attrValues (finalZfs.compatibleKernelPackages args)
        )
      );
  });

})
