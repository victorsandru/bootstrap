resource "helm_release" "cilium" {
  name       = "cilium"
  repository = "https://helm.cilium.io"
  chart      = "cilium"
  version    = "1.20.5"
  namespace  = "kube-system"

  values = [file("${path.module}/values.yaml")]

  lifecycle {
    ignore_changes  = all
    prevent_destroy = true
  }
}
