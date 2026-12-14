# sandbox-eks: the optional Kubernetes variant. Apply for a session, then destroy (control plane ~0.10 USD/hour).
locals {
  environment = "sandbox-eks"
  cidr        = "10.40.0.0/16"
}
