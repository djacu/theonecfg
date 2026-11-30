# Source of the community plugins from Noctalia's plugin store. The single
# place to bump them: each noctalia-community-plugin-* package takes one
# directory from it. These are third-party code that Noctalia runs as the
# user, so read the diff of every used plugin before bumping. Also check each
# one's plugin_api in its plugin.toml against the noctalia package's
# kCurrentPluginApiVersion (src/scripting/plugin_api.h); a newer one will not
# load.
{ fetchFromGitHub }:

fetchFromGitHub {
  owner = "noctalia-dev";
  repo = "community-plugins";
  rev = "506ee45438a4169e7c8881fa61f93d7b7dcdd89d";
  hash = "sha256-AdqXFtFOD2MfSAtqzj8soaqeVyb7lvvpKJw1s/mVJSI=";
}
