terraform {
  required_providers {
    helm = {
      source  = "opentofu/helm"
      version = "3.3.0"
    }
  }

  backend "kubernetes" {
    secret_suffix = "cilium"
    namespace     = "kube-system"
    config_path   = "~/.kube/config"
  }
}

provider "helm" {
  kubernetes = {
    config_path = "~/.kube/config"
  }
}
