inputs: {

  inherit (inputs.self) library;

  knownHosts = {
    argentite = {
      type = "desktop";
      forwardAgent = true;
      meshAddress = "10.10.0.3";
      sshOverMesh = true;
    };
    cassiterite = {
      type = "laptop";
      forwardAgent = true;
    };
    ilmenite = {
      type = "laptop";
      forwardAgent = true;
      meshAddress = "10.10.0.6";
      sshOverMesh = true;
    };
    magnetite = {
      type = "server";
      forwardAgent = false;
      meshAddress = "10.10.0.1";
      # The reserved address at DigitalOcean, not the droplet's own.
      publicAddress = "164.90.247.144";
    };
    malachite = {
      type = "laptop";
      forwardAgent = true;
    };
    scheelite = {
      type = "server";
      forwardAgent = true;
      meshAddress = "10.10.0.2";
    };
    test-vm = {
      type = "virtual";
      forwardAgent = false;
    };
    uraninite = {
      type = "live";
      forwardAgent = false;
    };
  };

  knownUsers = {
    djacu = {
      uid = 1000;
      name = "Daniel Baker";
      email = "dan@djacu.dev";
      username = "djacu";
    };
  };

}
