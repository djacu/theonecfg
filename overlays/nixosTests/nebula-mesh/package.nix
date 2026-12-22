{
  lib,
  nebula,
  runCommand,
  runTheonecfgNixOSTest,
}:
let

  # Exercises theonecfg.services.nebula together with the NixOS firewall.
  # VLAN 1 stands for the internet and VLAN 2 for the home LAN, which sits
  # behind a NAT router as the real one does.

  mesh = {
    lighthouse = "10.10.0.1";
    gateway = "10.10.0.2";
    roamer = "10.10.0.10";
  };

  # The test framework's VLAN 2.
  lanSubnet = "192.168.2.0/24";

  # A throwaway CA and one certificate and key per member.
  pki = runCommand "nebula-mesh-test-pki" { nativeBuildInputs = [ nebula ]; } ''
    mkdir $out && cd $out
    nebula-cert ca -name test -duration 87600h
    nebula-cert sign -name lighthouse -networks ${mesh.lighthouse}/24 -groups edge
    nebula-cert sign -name gateway -networks ${mesh.gateway}/24 -groups admin -unsafe-networks ${lanSubnet}
    nebula-cert sign -name roamer -networks ${mesh.roamer}/24 -groups admin
  '';

  member = name: {
    enable = true;
    caFile = "${pki}/ca.crt";
    certFile = "${pki}/${name}.crt";
    keyFile = "${pki}/${name}.key";
  };

  lighthouseOf = nodes: {
    meshAddress = mesh.lighthouse;
    publicAddress = nodes.lighthouse.networking.primaryIPAddress;
  };

  routerLanAddress = nodes: (lib.head nodes.router.networking.interfaces.eth2.ipv4.addresses).address;

  # A web server that answers every request with the node's name.
  web = name: {
    services.nginx = {
      enable = true;
      virtualHosts.default = {
        default = true;
        locations."/".return = "200 '${name}\\n'";
      };
    };
    networking.firewall.allowedTCPPorts = [ 80 ];
  };

in
runTheonecfgNixOSTest {
  name = "nebula-mesh";

  defaults =
    { pkgs, ... }:
    {
      # No address or default route from the framework's own eth0, so a
      # node reaches only what its VLANs and the mesh give it.
      networking.useDHCP = false;
      environment.systemPackages = [ pkgs.curl ];
    };

  nodes = {
    lighthouse = {
      virtualisation.vlans = [ 1 ];
      theonecfg.services.nebula = member "lighthouse" // {
        isLighthouse = true;
      };
    };

    router = {
      virtualisation.vlans = [
        1
        2
      ];
      networking.nat = {
        enable = true;
        externalInterface = "eth1";
        internalInterfaces = [ "eth2" ];
      };
    };

    gateway =
      { nodes, ... }:
      {
        imports = [ (web "gateway") ];
        virtualisation.vlans = [ 2 ];
        networking.defaultGateway = routerLanAddress nodes;
        theonecfg.services.nebula = member "gateway" // {
          lighthouse = lighthouseOf nodes;
        };
      };

    lanhost =
      { nodes, ... }:
      {
        imports = [ (web "lanhost") ];
        virtualisation.vlans = [ 2 ];
        networking.defaultGateway = routerLanAddress nodes;
      };

    roamer =
      { nodes, ... }:
      {
        virtualisation.vlans = [ 1 ];
        theonecfg.services.nebula = member "roamer" // {
          lighthouse = lighthouseOf nodes;
        };
      };
  };

  testScript = ''
    from datetime import timedelta

    start_all()
    for m in (lighthouse, gateway, roamer):
        m.wait_for_unit("nebula@homelab.service")

    # Members reach each other over the mesh, in both directions.
    roamer.wait_until_succeeds("ping -c1 -W2 10.10.0.2", timeout=timedelta(seconds=60))
    gateway.succeed("ping -c1 -W2 10.10.0.10")

    # Fixed port for members that stay put; a lighthouse always needs one.
    lighthouse.succeed("ss -lun | grep -q ':4242 '")
    gateway.succeed("ss -lun | grep -q ':4242 '")

    # The lighthouse holds a certificate no rule admits. The same request
    # from a member the rules admit is the control.
    assert roamer.succeed("curl -sf --max-time 4 http://10.10.0.2/").strip() == "gateway"
    lighthouse.fail("ping -c1 -W2 10.10.0.2")
    lighthouse.fail("ping -c1 -W2 10.10.0.10")
    lighthouse.fail("curl -sf --max-time 4 http://10.10.0.2/")

    # The query the owner's checks use works as root.
    roamer.succeed(
        "nebula ctl -socket /run/nebula/homelab/ctl.sock print-tunnel -json 10.10.0.2"
        " | tr -d ' \\n' | grep -q '\"currentRemote\":'"
    )
  '';
}
