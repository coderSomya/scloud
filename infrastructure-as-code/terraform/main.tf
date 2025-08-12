# Main Terraform Configuration
# ===========================

# Configure Terraform and providers
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2"
    }
  }
  
  # Remote state configuration
  backend "kubernetes" {
    secret_suffix = "terraform-state"
    namespace     = "terraform-system"
    in_cluster_config = true
  }
}

# Provider configurations
provider "kubernetes" {
  config_path = var.kubeconfig_path
}

provider "helm" {
  kubernetes {
    config_path = var.kubeconfig_path
  }
}

# Variables
variable "kubeconfig_path" {
  description = "Path to kubeconfig file"
  type        = string
  default     = "~/.kube/config"
}

variable "environment" {
  description = "Environment name (dev, staging, production)"
  type        = string
  default     = "dev"
  
  validation {
    condition     = contains(["dev", "staging", "production"], var.environment)
    error_message = "Environment must be one of: dev, staging, production."
  }
}

variable "cluster_name" {
  description = "Kubernetes cluster name"
  type        = string
  default     = "sovereign-cloud"
}

variable "domain_name" {
  description = "Domain name for the cluster"
  type        = string
  default     = "example.com"
}

variable "storage_class" {
  description = "Default storage class"
  type        = string
  default     = "longhorn-fast"
}

variable "ingress_class" {
  description = "Ingress class name"
  type        = string
  default     = "nginx"
}

variable "monitoring_enabled" {
  description = "Enable monitoring stack"
  type        = bool
  default     = true
}

variable "logging_enabled" {
  description = "Enable logging stack"
  type        = bool
  default     = true
}

variable "backup_enabled" {
  description = "Enable backup infrastructure"
  type        = bool
  default     = true
}

variable "security_enabled" {
  description = "Enable security stack"
  type        = bool
  default     = true
}

variable "networking_enabled" {
  description = "Enable networking infrastructure"
  type        = bool
  default     = true
}

# Local values
locals {
  common_labels = {
    Environment = var.environment
    Project     = "sovereign-cloud"
    ManagedBy   = "terraform"
    Owner       = "platform-team"
  }
  
  namespace_labels = merge(local.common_labels, {
    Component = "namespace"
  })
  
  app_labels = merge(local.common_labels, {
    Component = "application"
  })
  
  infra_labels = merge(local.common_labels, {
    Component = "infrastructure"
  })
}

# Data sources
data "kubernetes_namespace" "kube_system" {
  metadata {
    name = "kube-system"
  }
}

data "kubernetes_namespace" "default" {
  metadata {
    name = "default"
  }
}

# Create namespaces
resource "kubernetes_namespace" "terraform_system" {
  count = var.environment == "production" ? 1 : 0
  
  metadata {
    name = "terraform-system"
    labels = local.namespace_labels
  }
}

resource "kubernetes_namespace" "monitoring" {
  count = var.monitoring_enabled ? 1 : 0
  
  metadata {
    name = "monitoring"
    labels = local.namespace_labels
  }
}

resource "kubernetes_namespace" "logging" {
  count = var.logging_enabled ? 1 : 0
  
  metadata {
    name = "logging"
    labels = local.namespace_labels
  }
}

resource "kubernetes_namespace" "backup" {
  count = var.backup_enabled ? 1 : 0
  
  metadata {
    name = "backup"
    labels = local.namespace_labels
  }
}

resource "kubernetes_namespace" "security" {
  count = var.security_enabled ? 1 : 0
  
  metadata {
    name = "security"
    labels = local.namespace_labels
  }
}

resource "kubernetes_namespace" "networking" {
  count = var.networking_enabled ? 1 : 0
  
  metadata {
    name = "networking"
    labels = local.namespace_labels
  }
}

# Storage classes
resource "kubernetes_storage_class" "longhorn_fast" {
  metadata {
    name = "longhorn-fast"
    labels = local.infra_labels
  }
  
  storage_provisioner = "driver.longhorn.io"
  reclaim_policy     = "Delete"
  volume_binding_mode = "Immediate"
  
  parameters = {
    numberOfReplicas = "3"
    staleReplicaTimeout = "2880"
    fromBackup = ""
  }
}

resource "kubernetes_storage_class" "longhorn_ssd" {
  metadata {
    name = "longhorn-ssd"
    labels = local.infra_labels
  }
  
  storage_provisioner = "driver.longhorn.io"
  reclaim_policy     = "Delete"
  volume_binding_mode = "Immediate"
  
  parameters = {
    numberOfReplicas = "3"
    staleReplicaTimeout = "2880"
    fromBackup = ""
    nodeSelector = "storage=ssd"
  }
}

# Ingress controller
resource "helm_release" "nginx_ingress" {
  count = var.networking_enabled ? 1 : 0
  
  name       = "nginx-ingress"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  namespace  = "ingress-nginx"
  create_namespace = true
  
  set {
    name  = "controller.service.type"
    value = "LoadBalancer"
  }
  
  set {
    name  = "controller.resources.requests.cpu"
    value = "100m"
  }
  
  set {
    name  = "controller.resources.requests.memory"
    value = "128Mi"
  }
  
  set {
    name  = "controller.resources.limits.cpu"
    value = "500m"
  }
  
  set {
    name  = "controller.resources.limits.memory"
    value = "512Mi"
  }
  
  set {
    name  = "controller.config.enable-real-ip"
    value = "true"
  }
  
  set {
    name  = "controller.config.use-proxy-protocol"
    value = "true"
  }
  
  depends_on = [
    kubernetes_namespace.networking
  ]
}

# MetalLB load balancer
resource "helm_release" "metallb" {
  count = var.networking_enabled ? 1 : 0
  
  name       = "metallb"
  repository = "https://metallb.github.io/metallb"
  chart      = "metallb"
  namespace  = "metallb-system"
  create_namespace = true
  
  set {
    name  = "controller.resources.requests.cpu"
    value = "100m"
  }
  
  set {
    name  = "controller.resources.requests.memory"
    value = "128Mi"
  }
  
  set {
    name  = "controller.resources.limits.cpu"
    value = "500m"
  }
  
  set {
    name  = "controller.resources.limits.memory"
    value = "256Mi"
  }
  
  depends_on = [
    kubernetes_namespace.networking
  ]
}

# MetalLB IP address pools
resource "kubernetes_manifest" "metallb_ip_pool" {
  count = var.networking_enabled ? 1 : 0
  
  manifest = {
    apiVersion = "metallb.io/v1beta1"
    kind       = "IPAddressPool"
    metadata = {
      name      = "production-pool"
      namespace = "metallb-system"
    }
    spec = {
      addresses = [
        "192.168.1.240-192.168.1.250",
        "10.0.0.240-10.0.0.250"
      ]
    }
  }
  
  depends_on = [
    helm_release.metallb
  ]
}

# Monitoring stack (Prometheus + Grafana)
resource "helm_release" "prometheus" {
  count = var.monitoring_enabled ? 1 : 0
  
  name       = "prometheus"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  namespace  = "monitoring"
  create_namespace = true
  
  set {
    name  = "grafana.enabled"
    value = "true"
  }
  
  set {
    name  = "grafana.adminPassword"
    value = "admin123"
  }
  
  set {
    name  = "grafana.service.type"
    value = "LoadBalancer"
  }
  
  set {
    name  = "prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.storageClassName"
    value = var.storage_class
  }
  
  set {
    name  = "prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage"
    value = "50Gi"
  }
  
  depends_on = [
    kubernetes_namespace.monitoring
  ]
}

# Logging stack (ELK)
resource "helm_release" "elasticsearch" {
  count = var.logging_enabled ? 1 : 0
  
  name       = "elasticsearch"
  repository = "https://helm.elastic.co"
  chart      = "elasticsearch"
  namespace  = "logging"
  create_namespace = true
  
  set {
    name  = "replicas"
    value = "3"
  }
  
  set {
    name  = "volumeClaimTemplate.resources.requests.storage"
    value = "100Gi"
  }
  
  set {
    name  = "volumeClaimTemplate.spec.storageClassName"
    value = var.storage_class
  }
  
  depends_on = [
    kubernetes_namespace.logging
  ]
}

# Outputs
output "cluster_name" {
  description = "Kubernetes cluster name"
  value       = var.cluster_name
}

output "environment" {
  description = "Current environment"
  value       = var.environment
}

output "domain_name" {
  description = "Cluster domain name"
  value       = var.domain_name
}

output "storage_classes" {
  description = "Available storage classes"
  value = {
    fast = kubernetes_storage_class.longhorn_fast.metadata[0].name
    ssd  = kubernetes_storage_class.longhorn_ssd.metadata[0].name
  }
}

output "ingress_controller" {
  description = "Ingress controller information"
  value = var.networking_enabled ? {
    name = helm_release.nginx_ingress[0].name
    namespace = helm_release.nginx_ingress[0].namespace
    version = helm_release.nginx_ingress[0].version
  } : null
}

output "load_balancer" {
  description = "Load balancer information"
  value = var.networking_enabled ? {
    name = helm_release.metallb[0].name
    namespace = helm_release.metallb[0].namespace
    version = helm_release.metallb[0].version
  } : null
}

output "monitoring" {
  description = "Monitoring stack information"
  value = var.monitoring_enabled ? {
    name = helm_release.prometheus[0].name
    namespace = helm_release.prometheus[0].namespace
    version = helm_release.prometheus[0].version
  } : null
}

output "logging" {
  description = "Logging stack information"
  value = var.logging_enabled ? {
    name = helm_release.elasticsearch[0].name
    namespace = helm_release.elasticsearch[0].namespace
    version = helm_release.elasticsearch[0].version
  } : null
}
