#!/bin/bash

# Security & Compliance Infrastructure Deployment Script
# ===================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
FALCO_NAMESPACE="falco-system"
OPA_NAMESPACE="opa-system"
VAULT_NAMESPACE="vault-system"
SECURITY_NAMESPACE="security"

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

create_namespaces() {
    log_info "Creating security namespaces..."
    
    # Create Falco namespace
    if kubectl get namespace $FALCO_NAMESPACE &> /dev/null; then
        log_warning "Namespace $FALCO_NAMESPACE already exists"
    else
        kubectl create namespace $FALCO_NAMESPACE
        log_success "Namespace $FALCO_NAMESPACE created"
    fi
    
    # Create OPA namespace
    if kubectl get namespace $OPA_NAMESPACE &> /dev/null; then
        log_warning "Namespace $OPA_NAMESPACE already exists"
    else
        kubectl create namespace $OPA_NAMESPACE
        log_success "Namespace $OPA_NAMESPACE created"
    fi
    
    # Create Vault namespace
    if kubectl get namespace $VAULT_NAMESPACE &> /dev/null; then
        log_warning "Namespace $VAULT_NAMESPACE already exists"
    else
        kubectl create namespace $VAULT_NAMESPACE
        log_success "Namespace $VAULT_NAMESPACE created"
    fi
    
    # Create Security namespace
    if kubectl get namespace $SECURITY_NAMESPACE &> /dev/null; then
        log_warning "Namespace $SECURITY_NAMESPACE already exists"
    else
        kubectl create namespace $SECURITY_NAMESPACE
        log_success "Namespace $SECURITY_NAMESPACE created"
    fi
}

deploy_falco() {
    log_info "Deploying Falco runtime security..."
    
    # Add Falco Helm repository
    if helm repo list | grep -q "falco"; then
        log_warning "Falco repository already exists, updating..."
        helm repo update falco
    else
        helm repo add falco https://falcosecurity.github.io/charts
        helm repo update
    fi
    
    # Deploy Falco
    if helm list -n $FALCO_NAMESPACE | grep -q "falco"; then
        log_warning "Falco is already deployed, upgrading..."
        helm upgrade falco falco/falco \
            --namespace $FALCO_NAMESPACE \
            --set falco.jsonOutput=true \
            --set falco.webserver.enabled=true \
            --set falco.webserver.listenPort=9376 \
            --set falco.webserver.sslEnabled=false \
            --set falco.ebpf.enabled=false \
            --set falco.driver.kind=ebpf \
            --set falco.driver.ebpf.probe=auto \
            --wait \
            --timeout 10m
    else
        helm install falco falco/falco \
            --namespace $FALCO_NAMESPACE \
            --set falco.jsonOutput=true \
            --set falco.webserver.enabled=true \
            --set falco.webserver.listenPort=9376 \
            --set falco.webserver.sslEnabled=false \
            --set falco.ebpf.enabled=false \
            --set falco.driver.kind=ebpf \
            --set falco.driver.ebpf.probe=auto \
            --wait \
            --timeout 10m
    fi
    
    log_success "Falco deployed successfully"
}

deploy_opa() {
    log_info "Deploying OPA policy engine..."
    
    # Add OPA Helm repository
    if helm repo list | grep -q "opa"; then
        log_warning "OPA repository already exists, updating..."
        helm repo update opa
    else
        helm repo add opa https://open-policy-agent.github.io/kube-mgmt/charts
        helm repo update
    fi
    
    # Deploy OPA
    if helm list -n $OPA_NAMESPACE | grep -q "opa"; then
        log_warning "OPA is already deployed, upgrading..."
        helm upgrade opa opa/opa \
            --namespace $OPA_NAMESPACE \
            --set admissionController.enabled=true \
            --set admissionController.failurePolicy=Fail \
            --set admissionController.timeoutSeconds=3 \
            --set admissionController.validatingWebhookTimeoutSeconds=3 \
            --set admissionController.mutatingWebhookTimeoutSeconds=3 \
            --set admissionController.bypassPolicyExemptions.enabled=true \
            --set admissionController.bypassPolicyExemptions.exemptions[0].apiGroups[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].apiVersions[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].resources[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].upstreamURL="https://kubernetes.default.svc" \
            --wait \
            --timeout 10m
    else
        helm install opa opa/opa \
            --namespace $OPA_NAMESPACE \
            --set admissionController.enabled=true \
            --set admissionController.failurePolicy=Fail \
            --set admissionController.timeoutSeconds=3 \
            --set admissionController.validatingWebhookTimeoutSeconds=3 \
            --set admissionController.mutatingWebhookTimeoutSeconds=3 \
            --set admissionController.bypassPolicyExemptions.enabled=true \
            --set admissionController.bypassPolicyExemptions.exemptions[0].apiGroups[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].apiVersions[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].resources[0]="*" \
            --set admissionController.bypassPolicyExemptions.exemptions[0].upstreamURL="https://kubernetes.default.svc" \
            --wait \
            --timeout 10m
    fi
    
    log_success "OPA deployed successfully"
}

deploy_vault() {
    log_info "Deploying Vault secrets management..."
    
    # Add Vault Helm repository
    if helm repo list | grep -q "hashicorp"; then
        log_warning "HashiCorp repository already exists, updating..."
        helm repo update hashicorp
    else
        helm repo add hashicorp https://helm.releases.hashicorp.com
        helm repo update
    fi
    
    # Deploy Vault
    if helm list -n $VAULT_NAMESPACE | grep -q "vault"; then
        log_warning "Vault is already deployed, upgrading..."
        helm upgrade vault hashicorp/vault \
            --namespace $VAULT_NAMESPACE \
            --set server.dev.enabled=true \
            --set server.dev.devRootToken="dev-token-12345" \
            --set server.dev.standalone.enabled=true \
            --set server.dev.standalone.config="ui = true" \
            --set server.service.type=LoadBalancer \
            --wait \
            --timeout 10m
    else
        helm install vault hashicorp/vault \
            --namespace $VAULT_NAMESPACE \
            --set server.dev.enabled=true \
            --set server.dev.devRootToken="dev-token-12345" \
            --set server.dev.standalone.enabled=true \
            --set server.dev.standalone.config="ui = true" \
            --set server.service.type=LoadBalancer \
            --wait \
            --timeout 10m
    fi
    
    log_success "Vault deployed successfully"
}

configure_security_policies() {
    log_info "Configuring security policies..."
    
    # Create OPA policies
    kubectl create configmap opa-policies \
        --from-file=../opa-policies.yaml \
        -n $OPA_NAMESPACE \
        --dry-run=client -o yaml | kubectl apply -f -
    
    # Create Falco rules
    kubectl create configmap falco-rules \
        --from-file=../falco-rules.yaml \
        -n $FALCO_NAMESPACE \
        --dry-run=client -o yaml | kubectl apply -f -
    
    # Create security policies
    kubectl apply -f ../security-policies.yaml -n $SECURITY_NAMESPACE
    
    log_success "Security policies configured"
}

verify_deployment() {
    log_info "Verifying security deployment..."
    
    # Check Falco
    kubectl wait --for=condition=ready pod -l app=falco -n $FALCO_NAMESPACE --timeout=300s
    
    # Check OPA
    kubectl wait --for=condition=ready pod -l app=opa -n $OPA_NAMESPACE --timeout=300s
    
    # Check Vault
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=vault -n $VAULT_NAMESPACE --timeout=300s
    
    log_success "All security components are running"
}

show_status() {
    log_info "Security infrastructure status:"
    echo
    
    echo "Falco (Runtime Security):"
    kubectl get pods -n $FALCO_NAMESPACE -o wide
    
    echo
    echo "OPA (Policy Engine):"
    kubectl get pods -n $OPA_NAMESPACE -o wide
    
    echo
    echo "Vault (Secrets Management):"
    kubectl get pods -n $VAULT_NAMESPACE -o wide
    
    echo
    echo "Security Policies:"
    kubectl get configmaps -n $SECURITY_NAMESPACE
    
    echo
    echo "Services:"
    kubectl get svc -n $FALCO_NAMESPACE
    kubectl get svc -n $OPA_NAMESPACE
    kubectl get svc -n $VAULT_NAMESPACE
}

cleanup() {
    log_warning "Cleaning up security infrastructure..."
    
    # Remove Falco
    helm uninstall falco -n $FALCO_NAMESPACE --ignore-not-found=true
    
    # Remove OPA
    helm uninstall opa -n $OPA_NAMESPACE --ignore-not-found=true
    
    # Remove Vault
    helm uninstall vault -n $VAULT_NAMESPACE --ignore-not-found=true
    
    # Remove namespaces
    kubectl delete namespace $FALCO_NAMESPACE --ignore-not-found=true
    kubectl delete namespace $OPA_NAMESPACE --ignore-not-found=true
    kubectl delete namespace $VAULT_NAMESPACE --ignore-not-found=true
    kubectl delete namespace $SECURITY_NAMESPACE --ignore-not-found=true
    
    log_success "Cleanup completed"
}

# Main script
main() {
    log_info "Starting security infrastructure deployment..."
    
    case "${1:-deploy}" in
        "deploy")
            check_prerequisites
            create_namespaces
            deploy_falco
            deploy_opa
            deploy_vault
            configure_security_policies
            verify_deployment
            show_status
            log_success "Security infrastructure deployment completed successfully!"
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
            echo "  deploy  - Deploy security infrastructure (default)"
            echo "  verify  - Verify deployment"
            echo "  cleanup - Remove security infrastructure"
            echo "  status  - Show current status"
            exit 1
            ;;
    esac
}

# Handle script arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
