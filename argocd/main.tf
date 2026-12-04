variable "argocd_git_access_token" {
  type      = string
  sensitive = true
}

data "sops_file" "secrets" {
  source_file = "../secrets.enc.yaml"
}

locals {
  argocd_git_access_token = data.sops_file.secrets.data["argocd_git_access_token"]
}

resource "kubernetes_namespace" "argocd" {
  metadata {
    name = "argocd"
  }
}

# resource "helm_release" "argocd" {
#   name       = "argocd"
#   repository = "https://argoproj.github.io/argo-helm"
#   chart      = "argo-cd"
#   version    = "10.20.4"
#   namespace  = kubernetes_namespace.argocd.metadata[0].name

#   values = [yamlencode({
#     configs = {
#       cm = { "kustomize.buildOptions" = "--enable-helm" }
#     }
#   })]
# }

# resource "kubernetes_secret" "argocd_git_access_token" {
#   metadata {
#     name      = "argocd_git_access_token"
#     namespace = kubernetes_namespace.argocd.metadata[0].name
#     labels    = { "argocd.argoproj.io/secret-type" = "repository" }
#   }

#   data = {
#     type     = "git"
#     url      = "https://forgejo.lan.vslab.ca/victor/infra.git"
#     username = "argocd"
#     password = var.argocd_git_access_token
#   }

#   depends_on = [helm_release.argocd]
# }

# resource "helm_release" "root_app" {
#   name       = "root"
#   repository = "https://argoproj.github.io/argo-helm"
#   chart      = "argocd-apps"
#   version    = "2.0.10"
#   namespace  = kubernetes_namespace.argocd.metadata[0].name

#   values = [yamlencode({
#     applications = {
#       root = {
#         namespace = "argocd"
#         project   = "default"
#         source = {
#           repoURL        = "https://forgejo.lan.vslab.ca/victor/infra.git"
#           targetRevision = "main"
#           path           = "apps"
#         }
#         destination = {
#           server    = "https://kubernetes.default.svc"
#           namespace = "argocd"
#         }
#         syncPolicy = { automated = { selfHeal = true } }
#       }
#     }
#   })]

#   depends_on = [kubernetes_secret.argocd_git_access_token]
# }