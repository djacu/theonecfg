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
    desk = "10.10.0.3";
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
    nebula-cert sign -name desk -networks ${mesh.desk}/24 -groups admin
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
      # What an intruder with root on the rented server would add. Without
      # it the lighthouse has no route to the LAN range, and the probes
      # from it would fail for that reason alone.
      services.nebula.networks.homelab.settings.tun.unsafe_routes = [
        {
          route = lanSubnet;
          via = mesh.gateway;
        }
      ];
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
      { nodes, pkgs, ... }:
      {
        imports = [ (web "gateway") ];
        virtualisation.vlans = [ 2 ];
        networking.defaultGateway = routerLanAddress nodes;
        theonecfg.services.nebula = member "gateway" // {
          lighthouse = lighthouseOf nodes;
          gateway = {
            enable = true;
            lanInterface = "eth1";
          };
          lan.subnet = lanSubnet;
        };
        environment.systemPackages = [
          pkgs.jq
          pkgs.socat
        ];
      };

    # A second member on the home LAN, as a desktop is. The router keeps
    # UDP source ports where it can, so it listens on a port of its own.
    desk =
      { nodes, ... }:
      {
        virtualisation.vlans = [ 2 ];
        networking.defaultGateway = routerLanAddress nodes;
        theonecfg.services.nebula = member "desk" // {
          lighthouse = lighthouseOf nodes;
        };
        services.nebula.networks.homelab.listen.port = 4243;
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
          roaming.enable = true;
          lan = {
            subnet = lanSubnet;
            gatewayMeshAddress = mesh.gateway;
            dns = nodes.gateway.networking.primaryIPAddress;
          };
        };
      };
  };

  testScript =
    { nodes, ... }:
    ''
      from datetime import timedelta

      gw_lan = "${nodes.gateway.networking.primaryIPAddress}"
      lan_ip = "${nodes.lanhost.networking.primaryIPAddress}"

      start_all()
      for m in (lighthouse, gateway):
          m.wait_for_unit("nebula@homelab.service")

      # A roaming member does not start Nebula at boot.
      roamer.wait_for_unit("multi-user.target")
      roamer.fail("systemctl is-active nebula@homelab.service")
      roamer.succeed("systemctl start nebula@homelab.service")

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

      # A second member at home. The roamer has a route to its LAN address
      # through the gateway, and Nebula sends a handshake to every address
      # it knows for a member. That one must not leave: a tunnel inside the
      # tunnel loses full-size packets on a real network. The desk never
      # sees the roamer arrive from the gateway's address, and full-size
      # packets pass.
      desk.wait_for_unit("nebula@homelab.service")
      roamer.wait_until_succeeds("ping -c1 -W2 10.10.0.3", timeout=timedelta(seconds=60))
      roamer.succeed("ping -c3 -W2 -s 1272 10.10.0.3")
      desk.fail(
          "journalctl -u nebula@homelab.service --no-pager"
          f" | grep 'certName=roamer' | grep -q 'from={gw_lan}:'"
      )

      # The gateway's LAN address and a LAN-only host, through the mesh.
      assert roamer.succeed(f"curl -sf --max-time 8 http://{gw_lan}/").strip() == "gateway"
      assert roamer.succeed(f"curl -sf --max-time 8 http://{lan_ip}/").strip() == "lanhost"
      # The LAN-only host sees the gateway as the source.
      lanhost.succeed(f"grep -q '^{gw_lan} ' /var/log/nginx/access.log")
      roamer.succeed("ip route show 192.168.2.0/24 | grep -q 'dev nebula.homelab.*metric 2000'")
      roamer.fail("ss -lun | grep -q ':4242 '")

      # The lighthouse has a route into the tunnel for the LAN range, and the
      # gateway's rules still refuse it.
      lighthouse.succeed("ip route show 192.168.2.0/24 | grep -q 'dev nebula.homelab'")
      lighthouse.fail(f"curl -sf --max-time 4 http://{gw_lan}/")
      lighthouse.fail(f"curl -sf --max-time 4 http://{lan_ip}/")

      # scheelite has private container networks and port forwards into them.
      # The gateway forwards mesh to LAN and nothing else.
      gateway.succeed(
          "ip netns add inner"
          " && ip link add ve-inner type veth peer name eth0 netns inner"
          " && ip addr add 10.233.1.1/32 dev ve-inner && ip link set ve-inner up"
          " && ip route add 10.233.1.2/32 dev ve-inner"
          " && ip -n inner link set lo up && ip -n inner link set eth0 up"
          " && ip -n inner addr add 10.233.1.2/32 dev eth0"
          " && ip -n inner route add 10.233.1.1/32 dev eth0"
          " && ip -n inner route add default via 10.233.1.1 dev eth0"
          " && iptables -w -t nat -A PREROUTING -p tcp --dport 5435"
          " -j DNAT --to-destination 10.233.1.2:5432"
          " && systemd-run --unit=inner-listener ip netns exec inner"
          " /run/current-system/sw/bin/socat TCP-LISTEN:5432,fork,reuseaddr EXEC:/run/current-system/sw/bin/true"
      )
      probe = "timeout 3 bash -c '</dev/tcp/{}/{}'"
      gateway.wait_until_succeeds(probe.format("10.233.1.2", 5432), timeout=timedelta(seconds=30))  # control
      lanhost.succeed(f"ip route add 10.233.1.0/24 via {gw_lan}")
      lanhost.fail(probe.format("10.233.1.2", 5432))  # routed from the LAN
      lanhost.fail(probe.format(gw_lan, 5435))  # port forward, from the LAN
      roamer.fail(probe.format(gw_lan, 5435))  # port forward, from the mesh

      # What the LAN side sends to a member passes by rule, and not only
      # while Nebula still remembers the connection it answers: the
      # gateway reaches a member from its LAN address.
      gateway.succeed(f"ping -c2 -W2 -I {gw_lan} 10.10.0.10")

      # The other direction stays closed. A LAN host with a route to the
      # mesh through the gateway reaches no member. The kernel's forward
      # policy is the barrier.
      lanhost.succeed(f"ip route add 10.10.0.0/24 via {gw_lan}")
      lanhost.fail("ping -c1 -W2 10.10.0.10")

      # The policy holds through a firewall reload, and while the firewall
      # is stopped the gateway forwards nothing at all.
      gateway.succeed("systemctl reload firewall")
      gateway.succeed("iptables -S FORWARD | grep -qx -- '-P FORWARD DROP'")
      gateway.succeed("systemctl stop firewall")
      lanhost.fail(probe.format("10.233.1.2", 5432))
      lanhost.fail(probe.format(gw_lan, 5435))
      lanhost.fail("ping -c1 -W2 10.10.0.10")
      gateway.succeed("systemctl start firewall")
      assert roamer.succeed(f"curl -sf --max-time 8 http://{lan_ip}/").strip() == "lanhost"

      # The roaming member's rule is there once, also after a reload.
      roamer.succeed("systemctl reload firewall")
      roamer.succeed("test $(iptables -S OUTPUT | grep -c 'nebula.homelab') = 1")

      # At home: a LAN route at NetworkManager's wifi metric wins.
      roamer.succeed(
          "ip link add home0 type dummy && ip link set home0 up"
          " && ip addr add 192.168.2.200/24 dev home0 noprefixroute"
          " && ip route add 192.168.2.0/24 dev home0 metric 600"
      )
      roamer.succeed(f"ip route get {gw_lan} | grep -q 'dev home0'")
      roamer.succeed("ip link del home0")

      def nameservers():
          return roamer.succeed("grep '^nameserver' /etc/resolv.conf").split()[1::2]


      # Stand-ins for what the local network registers: the entry
      # NetworkManager makes on a real laptop, and one whose name sorts
      # before "nebula" in every locale. openresolv lists entries it has no
      # order for by name.
      local_dns = {"192.168.1.250", "192.168.1.251"}
      roamer.succeed("printf 'nameserver 192.168.1.250\\n' | resolvconf -a NetworkManager")
      roamer.succeed("printf 'nameserver 192.168.1.251\\n' | resolvconf -a eth9.dhcp")
      roamer.wait_for_unit("nebula-lan-dns.service")
      ns = nameservers()
      assert ns[0] == gw_lan and local_dns <= set(ns[1:]), ns

      # The entry comes back after a restart of Nebula and after a crash.
      for how in (
          "systemctl restart nebula@homelab.service",
          "systemctl kill -s KILL nebula@homelab.service",
      ):
          roamer.succeed(how)
          roamer.wait_until_succeeds(
              "systemctl is-active nebula-lan-dns.service"
              f" && grep -m1 '^nameserver' /etc/resolv.conf | grep -q '{gw_lan}'",
              timeout=timedelta(seconds=30),
          )

      # Unattended reboot of the gateway.
      gateway.shutdown()
      gateway.start()
      gateway.wait_for_unit("nebula@homelab.service")
      roamer.wait_until_succeeds(
          f"curl -sf --max-time 8 http://{lan_ip}/", timeout=timedelta(seconds=120)
      )
      gateway.succeed("iptables -S FORWARD | grep -qx -- '-P FORWARD DROP'")

      # Revocation. The gateway's Nebula is restarted with a block list:
      # first with a fingerprint that matches nothing, then with the
      # roamer's, as `nebula-cert print` gives it. Only the second shuts
      # the roamer out, and the desk still gets through.
      def gateway_with_blocklist(fingerprint):
          gateway.succeed(
              f"sed 's/blocklist: \[\]/blocklist: [\"{fingerprint}\"]/' /etc/nebula/homelab.yml"
              " > /run/nebula-revoked.yml"
              f" && grep -q {fingerprint} /run/nebula-revoked.yml"
              " && mkdir -p /run/systemd/system/nebula@homelab.service.d"
              " && printf '[Service]\\nExecStart=\\nExecStart=%s\\n'"
              " '/run/current-system/sw/bin/nebula -config /run/nebula-revoked.yml'"
              " > /run/systemd/system/nebula@homelab.service.d/revoked.conf"
              " && systemctl daemon-reload && systemctl restart nebula@homelab.service"
          )


      gateway_with_blocklist("0" * 64)
      roamer.wait_until_succeeds("ping -c1 -W2 10.10.0.2", timeout=timedelta(seconds=60))
      fingerprint = gateway.succeed(
          "nebula-cert print -json -path ${pki}/roamer.crt | jq -r '.[0].fingerprint'"
      ).strip()
      gateway_with_blocklist(fingerprint)
      desk.wait_until_succeeds("ping -c1 -W2 10.10.0.2", timeout=timedelta(seconds=60))
      roamer.fail("timeout 30 sh -c 'until ping -c1 -W2 10.10.0.2; do sleep 1; done'")

      # Mesh unreachable: the local server stays behind the LAN resolver.
      lighthouse.shutdown()
      ns = nameservers()
      assert ns[0] == gw_lan and local_dns <= set(ns[1:]), ns

      # Nebula stopped: the LAN resolver is gone, the local server is still there.
      roamer.systemctl("stop nebula@homelab.service")
      roamer.wait_until_fails(f"grep -q '{gw_lan}' /etc/resolv.conf")
      assert local_dns <= set(nameservers()), nameservers()
    '';
}
