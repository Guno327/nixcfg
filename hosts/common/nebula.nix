{ ... }:
{
  services.nebula.networks."mesh" = {
    tun.device = "nebula0";
    staticHostMap = {
      "100.100.0.101" = [ "129.213.176.29:4242" ];
      "100.100.0.102" = [ "129.80.18.138:4242" ];
      "100.100.0.103" = [ "157.151.252.34:4242" ];
    };
    lighthouses = [
      "100.100.0.101"
      "100.100.0.102"
      "100.100.0.103"
    ];
    firewall = {
      inbound = [
        {
          host = "any";
          proto = "any";
          port = "any";
        }
      ];
      outbound = [
        {
          host = "any";
          proto = "any";
          port = "any";
        }
      ];
    };
    settings = {
      firewall.unsafe_routes = [
        {
          route = "0.0.0.0/0";
          via = "100.100.0.1";
        }
      ];
    };
  };
}
