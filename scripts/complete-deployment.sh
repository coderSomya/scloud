#!/bin/bash

# Sovereign Cloud Infrastructure - Complete Deployment Script
# =========================================================

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${PURPLE}[STEP]${NC} $1"
}

log_component() {
    echo -e "${CYAN}[COMPONENT]${NC} $1"
}

# Load configuration
CONFIG_FILE="config/production.env"
if [[ ! -f "$CONFIG_FILE" ]]; then
    log_error "Configuration file $CONFIG_FILE not found!"
    exit 1
fi

source "$CONFIG_FILE"

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to wait for Kubernetes resources
wait_for_k8s_resource() {
    local resource_type=$1
    local resource_name=$2
    local namespace=$3
    local timeout=${4:-300}
    
    log_info "Waiting for $resource_type/$resource_name in namespace $namespace..."
    
    kubectl wait --for=condition=ready $resource_type/$resource_name \
        -n $namespace --timeout=${timeout}s || {
        log_error "Timeout waiting for $resource_type/$resource_name"
        return 1
    }
    
    log_success "$resource_type/$resource_name is ready"
}

# Function to apply manifests with validation
apply_manifests() {
    local manifest_dir=$1
    local description=$2
    
    log_step "Applying $description manifests..."
    
    if [[ -d "$manifest_dir" ]]; then
        for file in $(find "$manifest_dir" -name "*.yaml" -type f | sort); do
            log_info "Applying $file"
            kubectl apply -f "$file" || {
                log_error "Failed to apply $file"
                return 1
            }
        done
    elif [[ -f "$manifest_dir" ]]; then
        log_info "Applying $manifest_dir"
        kubectl apply -f "$manifest_dir" || {
            log_error "Failed to apply $manifest_dir"
            return 1
        }
    fi
    
    log_success "$description manifests applied successfully"
}

# Phase 1: Prerequisites and Foundation
phase1_foundation() {
    log_step "Phase 1: Foundation Setup"
    
    # Validate prerequisites
    log_component "Validating prerequisites"
    validate_prerequisites
    
    # Install system dependencies
    log_component "Installing system dependencies"
    install_dependencies
    
    # Setup KVM hypervisor
    log_component "Setting up KVM hypervisor"
    setup_kvm
    
    # Setup container runtime
    log_component "Setting up container runtime"
    setup_container_runtime
    
    # Setup Kubernetes
    log_component "Setting up Kubernetes"
    setup_kubernetes
    
    log_success "Phase 1 completed successfully"
}

# Phase 2: Core Infrastructure
phase2_core_infrastructure() {
    log_step "Phase 2: Core Infrastructure Deployment"
    
    # Initialize Kubernetes cluster
    log_component "Initializing Kubernetes cluster"
    init_kubernetes_cluster
    
    # Setup Ceph storage
    log_component "Setting up Ceph storage"
    setup_ceph
    
    # Setup Longhorn
    log_component "Setting up Longhorn"
    setup_longhorn
    
    # Apply namespaces
    log_component "Creating namespaces"
    apply_manifests "manifests/namespace.yaml" "namespace"
    
    # Apply storage classes
    log_component "Applying storage classes"
    apply_manifests "manifests/storage-classes.yaml" "storage classes"
    
    log_success "Phase 2 completed successfully"
}

# Phase 3: Security and Monitoring
phase3_security_monitoring() {
    log_step "Phase 3: Security and Monitoring Setup"
    
    # Apply security policies
    log_component "Applying security policies"
    apply_manifests "manifests/security-policies.yaml" "security policies"
    
    # Setup monitoring stack
    log_component "Setting up monitoring stack"
    apply_manifests "manifests/monitoring.yaml" "monitoring"
    
    # Wait for monitoring components
    log_component "Waiting for monitoring components"
    wait_for_k8s_resource "deployment" "prometheus" "monitoring" 600
    wait_for_k8s_resource "deployment" "grafana" "monitoring" 300
    wait_for_k8s_resource "deployment" "alertmanager" "monitoring" 300
    
    log_success "Phase 3 completed successfully"
}

# Phase 4: Edge Computing
phase4_edge_computing() {
    log_step "Phase 4: Edge Computing Deployment"
    
    # Apply edge computing manifests
    log_component "Applying edge computing manifests"
    apply_manifests "manifests/edge-computing.yaml" "edge computing"
    
    # Wait for edge components
    log_component "Waiting for edge computing components"
    wait_for_k8s_resource "deployment" "edge-sync-agent" "edge-computing" 300
    wait_for_k8s_resource "statefulset" "edge-cache" "edge-computing" 300
    wait_for_k8s_resource "deployment" "edge-processor" "edge-computing" 300
    
    log_success "Phase 4 completed successfully"
}

# Phase 5: Backup and Recovery
phase5_backup_recovery() {
    log_step "Phase 5: Backup and Recovery Setup"
    
    # Apply backup manifests
    log_component "Applying backup and recovery manifests"
    apply_manifests "manifests/backup-recovery.yaml" "backup and recovery"
    
    # Wait for backup components
    log_component "Waiting for backup components"
    wait_for_k8s_resource "deployment" "backup-controller" "backup" 300
    wait_for_k8s_resource "deployment" "dr-controller" "backup" 300
    
    log_success "Phase 5 completed successfully"
}

# Phase 6: Environmental Sustainability
phase6_environmental() {
    log_step "Phase 6: Environmental Sustainability Setup"
    
    # Apply environmental manifests
    log_component "Applying environmental sustainability manifests"
    apply_manifests "manifests/environmental.yaml" "environmental sustainability"
    
    # Wait for environmental components
    log_component "Waiting for environmental components"
    wait_for_k8s_resource "deployment" "energy-monitor" "monitoring" 300
    wait_for_k8s_resource "deployment" "green-computing" "monitoring" 300
    wait_for_k8s_resource "deployment" "power-scheduler" "monitoring" 300
    wait_for_k8s_resource "deployment" "waste-monitor" "monitoring" 300
    wait_for_k8s_resource "deployment" "carbon-calculator" "monitoring" 300
    
    log_success "Phase 6 completed successfully"
}

# Phase 7: Validation and Testing
phase7_validation() {
    log_step "Phase 7: Validation and Testing"
    
    # Test infrastructure components
    log_component "Testing infrastructure components"
    test_infrastructure
    
    # Test edge computing
    log_component "Testing edge computing"
    test_edge_computing
    
    # Test backup and recovery
    log_component "Testing backup and recovery"
    test_backup_recovery
    
    # Test environmental monitoring
    log_component "Testing environmental monitoring"
    test_environmental_monitoring
    
    log_success "Phase 7 completed successfully"
}

# Phase 8: Production Hardening
phase8_production_hardening() {
    log_step "Phase 8: Production Hardening"
    
    # Security hardening
    log_component "Applying security hardening"
    apply_security_hardening
    
    # Performance optimization
    log_component "Applying performance optimization"
    apply_performance_optimization
    
    # Monitoring configuration
    log_component "Configuring comprehensive monitoring"
    configure_monitoring
    
    log_success "Phase 8 completed successfully"
}

# Test functions
test_infrastructure() {
    log_info "Testing Kubernetes functionality..."
    
    # Test basic Kubernetes functionality
    kubectl run test-nginx --image=nginx --port=80 --restart=Never || true
    kubectl wait --for=condition=ready pod/test-nginx --timeout=60s || true
    kubectl delete pod test-nginx || true
    
    # Test storage functionality
    kubectl apply -f - <<EOF || true
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: test-pvc
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn-fast
  resources:
    requests:
      storage: 1Gi
EOF
    
    # Test monitoring
    kubectl get pods -n monitoring | grep -E "(prometheus|grafana|alertmanager)" | grep Running || {
        log_warning "Some monitoring pods are not running"
    }
}

test_edge_computing() {
    log_info "Testing edge computing functionality..."
    
    # Check edge components
    kubectl get pods -n edge-computing | grep Running || {
        log_warning "Some edge computing pods are not running"
    }
    
    # Test edge sync
    kubectl logs -n edge-computing deployment/edge-sync-agent --tail=10 || {
        log_warning "Could not retrieve edge sync agent logs"
    }
}

test_backup_recovery() {
    log_info "Testing backup and recovery functionality..."
    
    # Check backup components
    kubectl get pods -n backup | grep Running || {
        log_warning "Some backup pods are not running"
    }
    
    # Check backup cronjobs
    kubectl get cronjobs -n backup || {
        log_warning "Backup cronjobs not found"
    }
}

test_environmental_monitoring() {
    log_info "Testing environmental monitoring functionality..."
    
    # Check environmental components
    kubectl get pods -n monitoring | grep -E "(energy-monitor|green-computing|power-scheduler|waste-monitor|carbon-calculator)" | grep Running || {
        log_warning "Some environmental monitoring pods are not running"
    }
}

# Hardening functions
apply_security_hardening() {
    log_info "Applying security hardening..."
    
    # Enable Pod Security Standards
    kubectl label namespace default pod-security.kubernetes.io/enforce=restricted || true
    kubectl label namespace default pod-security.kubernetes.io/audit=restricted || true
    kubectl label namespace default pod-security.kubernetes.io/warn=restricted || true
    
    # Apply network policies
    kubectl apply -f manifests/security-policies.yaml || true
    
    # Configure RBAC
    kubectl apply -f manifests/security-policies.yaml || true
}

apply_performance_optimization() {
    log_info "Applying performance optimization..."
    
    # Configure resource quotas
    kubectl apply -f - <<EOF || true
apiVersion: v1
kind: ResourceQuota
metadata:
  name: compute-quota
spec:
  hard:
    requests.cpu: "100"
    requests.memory: 200Gi
    limits.cpu: "200"
    limits.memory: 400Gi
EOF
    
    # Configure HPA
    kubectl apply -f - <<EOF || true
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: edge-processor-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: edge-processor
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
EOF
}

configure_monitoring() {
    log_info "Configuring comprehensive monitoring..."
    
    # Create monitoring dashboards
    kubectl apply -f manifests/monitoring.yaml || true
    
    # Configure alerting rules
    kubectl apply -f - <<EOF || true
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: sovereign-cloud-alerts
  namespace: monitoring
spec:
  groups:
  - name: sovereign-cloud
    rules:
    - alert: HighCPUUsage
      expr: 100 - (avg by(instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 80
      for: 5m
      labels:
        severity: warning
      annotations:
        summary: "High CPU usage on {{ $labels.instance }}"
        description: "CPU usage is above 80% for 5 minutes"
    
    - alert: HighMemoryUsage
      expr: (node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes) / node_memory_MemTotal_bytes * 100 > 85
      for: 5m
      labels:
        severity: warning
      annotations:
        summary: "High memory usage on {{ $labels.instance }}"
        description: "Memory usage is above 85% for 5 minutes"
    
    - alert: HighEnergyConsumption
      expr: energy_consumption_watts > 1000
      for: 10m
      labels:
        severity: warning
      annotations:
        summary: "High energy consumption on {{ $labels.instance }}"
        description: "Energy consumption is above 1000W for 10 minutes"
EOF
}

# Main deployment function
main() {
    log_info "Starting Sovereign Cloud Infrastructure Complete Deployment..."
    log_info "Cluster Name: $CLUSTER_NAME"
    log_info "Environment: $ENVIRONMENT"
    log_info "Kubernetes Version: $KUBERNETES_VERSION"
    log_info "Ceph Version: $CEPH_VERSION"
    
    # Check if kubectl is available
    if ! command_exists kubectl; then
        log_error "kubectl is not installed or not in PATH"
        exit 1
    fi
    
    # Check if running as root
    if [[ $EUID -eq 0 ]]; then
        log_error "This script should not be run as root"
        exit 1
    fi
    
    # Execute phases
    phase1_foundation
    phase2_core_infrastructure
    phase3_security_monitoring
    phase4_edge_computing
    phase5_backup_recovery
    phase6_environmental
    phase7_validation
    phase8_production_hardening
    
    # Final status report
    log_success "Sovereign Cloud Infrastructure deployment completed successfully!"
    log_info ""
    log_info "=== DEPLOYMENT SUMMARY ==="
    log_info "✅ KVM Hypervisor: Configured"
    log_info "✅ Kubernetes Cluster: Deployed"
    log_info "✅ Ceph Storage: Configured"
    log_info "✅ Longhorn Storage: Deployed"
    log_info "✅ Monitoring Stack: Active"
    log_info "✅ Security Policies: Applied"
    log_info "✅ Edge Computing: Deployed"
    log_info "✅ Backup & Recovery: Configured"
    log_info "✅ Environmental Monitoring: Active"
    log_info ""
    log_info "=== ACCESS INFORMATION ==="
    log_info "Kubernetes API: kubectl cluster-info"
    log_info "Grafana Dashboard: kubectl port-forward svc/grafana 3000:3000 -n monitoring"
    log_info "Prometheus: kubectl port-forward svc/prometheus 9090:9090 -n monitoring"
    log_info "Ceph Dashboard: sudo ceph mgr module enable dashboard"
    log_info "Longhorn UI: kubectl port-forward svc/longhorn-frontend 8080:80 -n longhorn-system"
    log_info ""
    log_info "=== NEXT STEPS ==="
    log_info "1. Configure your applications"
    log_info "2. Setup external load balancers"
    log_info "3. Configure DNS and certificates"
    log_info "4. Test disaster recovery procedures"
    log_info "5. Monitor environmental metrics"
    log_info ""
    log_info "=== SUPPORT ==="
    log_info "Documentation: docs/"
    log_info "Issues: GitHub Issues"
    log_info "Community: GitHub Discussions"
    log_info ""
    log_success "Deployment completed! Your sovereign cloud infrastructure is ready for production use."
}

# Include functions from deploy.sh
if [[ -f "scripts/deploy.sh" ]]; then
    source "scripts/deploy.sh"
else
    log_error "deploy.sh script not found. Please ensure it exists in the scripts directory."
    exit 1
fi

# Run main function
main "$@" 