#!/bin/bash

# MetalLB Load Balancer Deployment Script
# ======================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
NAMESPACE="metallb-system"
CHART_NAME="metallb"
REPO_URL="https://metallb.github.io/metallb"
CHART_VERSION="0.13.12"

# Functions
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

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if kubectl is installed
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl is not installed. Please install kubectl first."
        exit 1
    fi
    
    # Check if helm is installed
    if ! command -v helm &> /dev/null; then
        log_error "helm is not installed. Please install helm first."
        exit 1
    fi
    
    # Check if we can connect to the cluster
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Cannot connect to Kubernetes cluster. Please check your kubeconfig."
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

create_namespace() {
    log_info "Creating namespace: $NAMESPACE"
    
    if kubectl get namespace $NAMESPACE &> /dev/null; then
        log_warning "Namespace $NAMESPACE already exists"
    else
        kubectl create namespace $NAMESPACE
        log_success "Namespace $NAMESPACE created"
    fi
}

add_helm_repo() {
    log_info "Adding MetalLB Helm repository..."
    
    if helm repo list | grep -q "metallb"; then
        log_warning "MetalLB repository already exists, updating..."
        helm repo update metallb
    else
        helm repo add metallb $REPO_URL
        helm repo update
    fi
    
    log_success "Helm repository added and updated"
}

deploy_metallb() {
    log_info "Deploying MetalLB..."
    
    # Check if MetalLB is already deployed
    if helm list -n $NAMESPACE | grep -q $CHART_NAME; then
        log_warning "MetalLB is already deployed, upgrading..."
        helm upgrade $CHART_NAME metallb/metallb \
            --namespace $NAMESPACE \
            --version $CHART_VERSION \
            --set controller.resources.requests.cpu=100m \
            --set controller.resources.requests.memory=128Mi \
            --set controller.resources.limits.cpu=500m \
            --set controller.resources.limits.memory=256Mi \
            --wait \
            --timeout 10m
    else
        helm install $CHART_NAME metallb/metallb \
            --namespace $NAMESPACE \
            --version $CHART_VERSION \
            --set controller.resources.requests.cpu=100m \
            --set controller.resources.requests.memory=128Mi \
            --set controller.resources.limits.cpu=500m \
            --set controller.resources.limits.memory=256Mi \
            --wait \
            --timeout 10m
    fi
    
    log_success "MetalLB deployed successfully"
}

configure_ip_pools() {
    log_info "Configuring IP address pools..."
    
    # Create IP address pool
    cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: production-pool
  namespace: $NAMESPACE
spec:
  addresses:
  - 192.168.1.240-192.168.1.250
  - 10.0.0.240-10.0.0.250
EOF

    # Create L2 advertisement
    cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: production-l2
  namespace: $NAMESPACE
spec:
  ipAddressPools:
  - production-pool
EOF

    log_success "IP address pools configured"
}

verify_deployment() {
    log_info "Verifying deployment..."
    
    # Check if MetalLB pods are running
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=metallb -n $NAMESPACE --timeout=300s
    
    # Check if services are created
    if kubectl get svc -n $NAMESPACE | grep -q "metallb"; then
        log_success "MetalLB services are running"
    else
        log_error "MetalLB services are not running"
        exit 1
    fi
    
    # Check if IP pools are configured
    if kubectl get ipaddresspools -n $NAMESPACE | grep -q "production-pool"; then
        log_success "IP address pools are configured"
    else
        log_error "IP address pools are not configured"
        exit 1
    fi
}

show_status() {
    log_info "MetalLB deployment status:"
    echo
    
    echo "Pods:"
    kubectl get pods -n $NAMESPACE -o wide
    
    echo
    echo "Services:"
    kubectl get svc -n $NAMESPACE
    
    echo
    echo "IP Address Pools:"
    kubectl get ipaddresspools -n $NAMESPACE
    
    echo
    echo "L2 Advertisements:"
    kubectl get l2advertisements -n $NAMESPACE
    
    echo
    echo "Events:"
    kubectl get events -n $NAMESPACE --sort-by='.lastTimestamp' | tail -10
}

cleanup() {
    log_warning "Cleaning up MetalLB deployment..."
    
    # Remove IP pools and advertisements
    kubectl delete ipaddresspools --all -n $NAMESPACE --ignore-not-found=true
    kubectl delete l2advertisements --all -n $NAMESPACE --ignore-not-found=true
    
    # Uninstall MetalLB
    helm uninstall $CHART_NAME -n $NAMESPACE --ignore-not-found=true
    
    # Remove namespace
    kubectl delete namespace $NAMESPACE --ignore-not-found=true
    
    log_success "Cleanup completed"
}

# Main script
main() {
    log_info "Starting MetalLB deployment..."
    
    case "${1:-deploy}" in
        "deploy")
            check_prerequisites
            create_namespace
            add_helm_repo
            deploy_metallb
            configure_ip_pools
            verify_deployment
            show_status
            log_success "MetalLB deployment completed successfully!"
            ;;
        "verify")
            verify_deployment
            show_status
            ;;
        "cleanup")
            cleanup
            ;;
        "status")
            show_status
            ;;
        *)
            echo "Usage: $0 {deploy|verify|cleanup|status}"
            echo "  deploy  - Deploy MetalLB (default)"
            echo "  verify  - Verify deployment"
            echo "  cleanup - Remove MetalLB"
            echo "  status  - Show current status"
            exit 1
            ;;
    esac
}

# Handle script arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
