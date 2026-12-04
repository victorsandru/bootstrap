terraform {
  required_providers {
    helm = {
      source  = "opentofu/helm"
      version = "3.3.0"
    }
    kubernetes = {
      source  = "opentofu/kubernetes"
      version = "3.6.0"
    }
    sops = {
      source  = "carlpett/sops"
      version = "1.3"
    }
  }
}

provider "helm" {
  kubernetes {
    config_path = "~/pi.kubeconfig"
  }
}

provider "kubernetes" {
  config_path = "~/pi.kubeconfig"
}