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

  backend "kubernetes" {
    secret_suffix = "argocd"
    namespace     = "kube-system"
    config_path   = "~/.kube/config"
  }
}

provider "helm" {
  kubernetes = {
    config_path = "~/.kube/config"
  }
}

provider "kubernetes" {
  config_path = "~/.kube/config"
}