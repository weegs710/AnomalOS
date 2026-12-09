{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.k8sLab.enable {
    packages = with pkgs; [
      cloud-utils
      cri-tools
      etcd
      k9s
      kubectl
      kubectx
      kubernetes-helm
      kustomize
      stern
      yq-go
    ];
  };
}
