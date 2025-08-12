#!/bin/bash

# Infrastructure as Code Deployment Script
# ======================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
ENVIRONMENT="${ENVIRONMENT:-dev}"
CLUSTER_NAME="${CLUSTER_NAME:-sovereign-cloud}"
DOMAIN_NAME="${DOMAIN_NAME:-example.com}"
TERRAFORM_DIR="terraform"
ANSIBLE_DIR="ansible"
ARGOCD_DIR="argocd"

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
    
    # Check if terraform is installed
    if ! command -v terraform &> /dev/null; then
        log_error "terraform is not installed. Please install terraform first."
        exit 1
    fi
    
    # Check if ansible is installed
    if ! command -v ansible &> /dev/null; then
        log_error "ansible is not installed. Please install ansible first."
        exit 1
    fi
    
    # Check if we can connect to the cluster
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Cannot connect to Kubernetes cluster. Please check your kubeconfig."
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

validate_environment() {
    log_info "Validating environment: $ENVIRONMENT"
    
    case $ENVIRONMENT in
        "dev"|"staging"|"production")
            log_success "Environment $ENVIRONMENT is valid"
            ;;
        *)
            log_error "Invalid environment: $ENVIRONMENT. Must be one of: dev, staging, production"
            exit 1
            ;;
    esac
}

deploy_terraform_infrastructure() {
    log_info "Deploying Terraform infrastructure..."
    
    cd $TERRAFORM_DIR
    
    # Initialize Terraform
    log_info "Initializing Terraform..."
    terraform init
    
    # Plan Terraform changes
    log_info "Planning Terraform changes..."
    terraform plan \
        -var="environment=$ENVIRONMENT" \
        -var="cluster_name=$CLUSTER_NAME" \
        -var="domain_name=$DOMAIN_NAME" \
        -out=tfplan
    
    # Apply Terraform changes
    log_info "Applying Terraform changes..."
    terraform apply tfplan
    
    # Get outputs
    log_info "Terraform outputs:"
    terraform output
    
    cd ..
    
    log_success "Terraform infrastructure deployed successfully"
}

deploy_argocd() {
    log_info "Deploying ArgoCD..."
    
    # Add ArgoCD Helm repository
    if helm repo list | grep -q "argo"; then
        log_warning "ArgoCD repository already exists, updating..."
        helm repo update argo
    else
        helm repo add argo https://argoproj.github.io/argo-helm
        helm repo update
    fi
    
    # Create ArgoCD namespace
    if kubectl get namespace argocd &> /dev/null; then
        log_warning "Namespace argocd already exists"
    else
        kubectl create namespace argocd
        log_success "Namespace argocd created"
    fi
    
    # Deploy ArgoCD
    if helm list -n argocd | grep -q "argocd"; then
        log_warning "ArgoCD is already deployed, upgrading..."
        helm upgrade argocd argo/argo-cd \
            --namespace argocd \
            --set server.service.type=LoadBalancer \
            --set server.ingress.enabled=true \
            --set server.ingress.hosts[0]=argocd.$DOMAIN_NAME \
            --set server.ingress.tls[0].secretName=argocd-tls \
            --set server.ingress.tls[0].hosts[0]=argocd.$DOMAIN_NAME \
            --set server.ingress.annotations."kubernetes\.io/ingress\.class"=nginx \
            --set server.ingress.annotations."cert-manager\.io/cluster-issuer"=letsencrypt-prod \
            --wait \
            --timeout 15m
    else
        helm install argocd argo/argo-cd \
            --namespace argocd \
            --set server.service.type=LoadBalancer \
            --set server.ingress.enabled=true \
            --set server.ingress.hosts[0]=argocd.$DOMAIN_NAME \
            --set server.ingress.tls[0].secretName=argocd-tls \
            --set server.ingress.tls[0].hosts[0]=argocd.$DOMAIN_NAME \
            --set server.ingress.annotations."kubernetes\.io/ingress\.class"=nginx \
            --set server.ingress.annotations."cert-manager\.io/cluster-issuer"=letsencrypt-prod \
            --wait \
            --timeout 15m
    fi
    
    # Wait for ArgoCD to be ready
    log_info "Waiting for ArgoCD to be ready..."
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=argocd-server -n argocd --timeout=300s
    
    # Get ArgoCD admin password
    ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)
    log_info "ArgoCD admin password: $ARGOCD_PASSWORD"
    
    log_success "ArgoCD deployed successfully"
}

deploy_argocd_applications() {
    log_info "Deploying ArgoCD applications..."
    
    # Wait for ArgoCD to be fully ready
    sleep 30
    
    # Apply ArgoCD applications
    kubectl apply -f $ARGOCD_DIR/applications.yaml
    
    # Wait for applications to be synced
    log_info "Waiting for ArgoCD applications to sync..."
    kubectl wait --for=condition=healthy application --all -n argocd --timeout=600s
    
    log_success "ArgoCD applications deployed successfully"
}

run_ansible_playbooks() {
    log_info "Running Ansible playbooks..."
    
    cd $ANSIBLE_DIR
    
    # Check if inventory exists
    if [ ! -f "inventory/$ENVIRONMENT.yml" ]; then
        log_warning "Inventory file for environment $ENVIRONMENT not found, skipping Ansible deployment"
        cd ..
        return 0
    fi
    
    # Run main playbook
    log_info "Running main Ansible playbook..."
    ansible-playbook \
        -i "inventory/$ENVIRONMENT.yml" \
        --become \
        --become-method=sudo \
        --become-user=root \
        playbooks/main.yml \
        --extra-vars "environment=$ENVIRONMENT cluster_name=$CLUSTER_NAME"
    
    cd ..
    
    log_success "Ansible playbooks completed successfully"
}

verify_deployment() {
    log_info "Verifying infrastructure deployment..."
    
    # Check ArgoCD
    if kubectl get pods -n argocd | grep -q "Running"; then
        log_success "ArgoCD is running"
    else
        log_error "ArgoCD is not running properly"
        exit 1
    fi
    
    # Check ArgoCD applications
    if kubectl get application -n argocd | grep -q "Healthy"; then
        log_success "ArgoCD applications are healthy"
    else
        log_warning "Some ArgoCD applications may not be healthy"
    fi
    
    # Check Terraform state
    cd $TERRAFORM_DIR
    if terraform show &> /dev/null; then
        log_success "Terraform state is valid"
    else
        log_error "Terraform state is invalid"
        exit 1
    fi
    cd ..
    
    log_success "Infrastructure deployment verification completed"
}

show_status() {
    log_info "Infrastructure deployment status:"
    echo
    
    echo "Environment: $ENVIRONMENT"
    echo "Cluster: $CLUSTER_NAME"
    echo "Domain: $DOMAIN_NAME"
    echo
    
    echo "ArgoCD Status:"
    kubectl get pods -n argocd -o wide
    
    echo
    echo "ArgoCD Applications:"
    kubectl get application -n argocd
    
    echo
    echo "Terraform State:"
    cd $TERRAFORM_DIR
    terraform show -json | jq -r '.values.outputs | to_entries[] | "\(.key): \(.value.value)"' 2>/dev/null || echo "Terraform state not available"
    cd ..
    
    echo
    echo "Kubernetes Resources:"
    kubectl get all --all-namespaces | grep -E "(argocd|monitoring|security|networking)"
}

cleanup() {
    log_warning "Cleaning up infrastructure..."
    
    # Remove ArgoCD applications
    kubectl delete application --all -n argocd --ignore-not-found=true
    
    # Remove ArgoCD
    helm uninstall argocd -n argocd --ignore-not-found=true
    
    # Remove ArgoCD namespace
    kubectl delete namespace argocd --ignore-not-found=true
    
    # Destroy Terraform infrastructure
    cd $TERRAFORM_DIR
    terraform destroy -auto-approve \
        -var="environment=$ENVIRONMENT" \
        -var="cluster_name=$CLUSTER_NAME" \
        -var="domain_name=$DOMAIN_NAME"
    cd ..
    
    log_success "Cleanup completed"
}

# Main script
main() {
    log_info "Starting infrastructure as code deployment..."
    
    case "${1:-deploy}" in
        "deploy")
            check_prerequisites
            validate_environment
            deploy_terraform_infrastructure
            deploy_argocd
            deploy_argocd_applications
            run_ansible_playbooks
            verify_deployment
            show_status
            log_success "Infrastructure as code deployment completed successfully!"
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
        "terraform")
            check_prerequisites
            validate_environment
            deploy_terraform_infrastructure
            ;;
        "argocd")
            check_prerequisites
            deploy_argocd
            deploy_argocd_applications
            ;;
        "ansible")
            check_prerequisites
            validate_environment
            run_ansible_playbooks
            ;;
        *)
            echo "Usage: $0 {deploy|verify|cleanup|status|terraform|argocd|ansible}"
            echo "  deploy   - Deploy complete infrastructure (default)"
            echo "  verify   - Verify deployment"
            echo "  cleanup  - Remove infrastructure"
            echo "  status   - Show current status"
            echo "  terraform - Deploy only Terraform infrastructure"
            echo "  argocd   - Deploy only ArgoCD"
            echo "  ansible  - Run only Ansible playbooks"
            exit 1
            ;;
    esac
}

# Handle script arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
