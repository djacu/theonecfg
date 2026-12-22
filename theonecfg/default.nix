inputs: {

  inherit (inputs.self) library;

  knownHosts = {
    argentite = {
      type = "desktop";
      forwardAgent = true;
      meshAddress = "10.10.0.3";
    };
    cassiterite = {
      type = "laptop";
      forwardAgent = true;
    };
    ilmenite = {
      type = "laptop";
      forwardAgent = true;
      meshAddress = "10.10.0.6";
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
