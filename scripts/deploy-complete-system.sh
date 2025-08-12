#!/bin/bash

# Complete Sovereign Cloud Infrastructure Deployment Script
# ======================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Configuration
ENVIRONMENT="${ENVIRONMENT:-dev}"
CLUSTER_NAME="${CLUSTER_NAME:-sovereign-cloud}"
DOMAIN_NAME="${DOMAIN_NAME:-example.com}"
DEPLOYMENT_ORDER=(
    "core-infrastructure"
    "networking-loadbalancing"
    "security-compliance"
    "infrastructure-as-code"
    "monitoring-logging"
    "backup-recovery"
    "applications"
)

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

log_step() {
    echo -e "${PURPLE}[STEP]${NC} $1"
}

log_component() {
    echo -e "${CYAN}[COMPONENT]${NC} $1"
}

print_banner() {
    echo
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                                                              ║"
    echo "║           Sovereign Cloud Infrastructure                     ║"
    echo "║                Complete System Deployment                    ║"
    echo "║                                                              ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo
    echo "Environment: $ENVIRONMENT"
    echo "Cluster: $CLUSTER_NAME"
    echo "Domain: $DOMAIN_NAME"
    echo "Timestamp: $(date)"
    echo
}

check_prerequisites() {
    log_info "Checking system prerequisites..."
    
    # Check required tools
    local tools=("kubectl" "helm" "terraform" "ansible" "jq")
    local missing_tools=()
    
    for tool in "${tools[@]}"; do
        if ! command -v "$tool" &> /dev/null; then
            missing_tools+=("$tool")
        fi
    done
    
    if [ ${#missing_tools[@]} -ne 0 ]; then
        log_error "Missing required tools: ${missing_tools[*]}"
        log_error "Please install the missing tools before proceeding."
        exit 1
    fi
    
    # Check Kubernetes cluster access
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Cannot connect to Kubernetes cluster. Please check your kubeconfig."
        exit 1
    fi
    
    # Check cluster version
    local k8s_version=$(kubectl version --short --client | cut -d' ' -f3 | cut -d'.' -f1,2)
    log_info "Kubernetes version: $k8s_version"
    
    log_success "All prerequisites are satisfied"
}

validate_environment() {
    log_info "Validating deployment environment..."
    
    case $ENVIRONMENT in
        "dev"|"staging"|"production")
            log_success "Environment $ENVIRONMENT is valid"
            ;;
        *)
            log_error "Invalid environment: $ENVIRONMENT. Must be one of: dev, staging, production"
            exit 1
            ;;
    esac
    
    # Environment-specific validations
    if [ "$ENVIRONMENT" = "production" ]; then
        log_warning "Production environment detected - additional safety checks enabled"
        
        # Check if running in production context
        if [ "$(kubectl config current-context)" = "minikube" ]; then
            log_error "Cannot deploy production environment to minikube context"
            exit 1
        fi
        
        # Confirm production deployment
        read -p "Are you sure you want to deploy to PRODUCTION? (type 'yes' to confirm): " confirm
        if [ "$confirm" != "yes" ]; then
            log_error "Production deployment cancelled by user"
            exit 1
        fi
    fi
}

deploy_core_infrastructure() {
    log_component "Core Infrastructure"
    
    log_step "Deploying core Kubernetes resources..."
    kubectl apply -f manifests/namespace.yaml
    kubectl apply -f manifests/storage-classes.yaml
    
    log_step "Deploying web dashboard..."
    kubectl apply -f manifests/web-ui.yaml
    
    log_success "Core infrastructure deployed"
}

deploy_networking_loadbalancing() {
    log_component "Networking & Load Balancing"
    
    log_step "Deploying MetalLB load balancer..."
    cd networking-loadbalancing
    ./scripts/deploy-loadbalancer.sh deploy
    cd ..
    
    log_step "Deploying PXE boot server..."
    kubectl apply -f networking-loadbalancing/pxe-config.yaml
    
    log_success "Networking infrastructure deployed"
}

deploy_security_compliance() {
    log_component "Security & Compliance"
    
    log_step "Deploying security stack..."
    cd security-compliance
    ./scripts/deploy-security.sh deploy
    cd ..
    
    log_success "Security infrastructure deployed"
}

deploy_infrastructure_as_code() {
    log_component "Infrastructure as Code"
    
    log_step "Deploying Terraform infrastructure..."
    cd infrastructure-as-code
    ./scripts/deploy-infrastructure.sh terraform
    cd ..
    
    log_step "Deploying ArgoCD..."
    cd infrastructure-as-code
    ./scripts/deploy-infrastructure.sh argocd
    cd ..
    
    log_success "Infrastructure as code deployed"
}

deploy_monitoring_logging() {
    log_component "Monitoring & Logging"
    
    log_step "Deploying monitoring stack..."
    kubectl apply -f manifests/monitoring.yaml
    
    log_step "Deploying logging stack..."
    kubectl apply -f manifests/logging.yaml
    
    log_success "Monitoring and logging deployed"
}

deploy_backup_recovery() {
    log_component "Backup & Recovery"
    
    log_step "Deploying backup infrastructure..."
    kubectl apply -f manifests/backup-recovery.yaml
    
    log_success "Backup and recovery deployed"
}

deploy_applications() {
    log_component "Applications"
    
    log_step "Deploying application templates..."
    kubectl apply -f templates/
    
    log_step "Deploying example applications..."
    kubectl apply -f examples/
    
    log_success "Applications deployed"
}

verify_deployment() {
    log_info "Verifying complete system deployment..."
    
    # Check all namespaces
    local namespaces=("default" "monitoring" "logging" "backup" "security" "networking" "falco-system" "opa-system" "vault-system" "metallb-system" "pxe-system")
    
    for ns in "${namespaces[@]}"; do
        if kubectl get namespace "$ns" &> /dev/null; then
            log_success "Namespace $ns exists"
        else
            log_warning "Namespace $ns not found"
        fi
    done
    
    # Check critical pods
    log_step "Checking critical system pods..."
    kubectl wait --for=condition=ready pod -l app=web-dashboard --timeout=300s || log_warning "Web dashboard not ready"
    kubectl wait --for=condition=ready pod -l app=metallb --timeout=300s || log_warning "MetalLB not ready"
    kubectl wait --for=condition=ready pod -l app=falco --timeout=300s || log_warning "Falco not ready"
    
    # Check services
    log_step "Checking services..."
    kubectl get svc --all-namespaces | grep -E "(LoadBalancer|ClusterIP)" | head -10
    
    log_success "System deployment verification completed"
}

show_system_status() {
    log_info "Complete system status:"
    echo
    
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                    System Overview                          ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo
    
    echo "Environment: $ENVIRONMENT"
    echo "Cluster: $CLUSTER_NAME"
    echo "Domain: $DOMAIN_NAME"
    echo "Deployment Time: $(date)"
    echo
    
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                    Component Status                         ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo
    
    # Core Infrastructure
    echo "🌐 Core Infrastructure:"
    kubectl get pods -n default -l app=web-dashboard --no-headers | wc -l | xargs echo "  Web Dashboard: $1 pods"
    
    # Networking
    echo "🌐 Networking & Load Balancing:"
    kubectl get pods -n metallb-system --no-headers | wc -l | xargs echo "  MetalLB: $1 pods"
    kubectl get pods -n pxe-system --no-headers | wc -l | xargs echo "  PXE Server: $1 pods"
    
    # Security
    echo "🛡️  Security & Compliance:"
    kubectl get pods -n falco-system --no-headers | wc -l | xargs echo "  Falco: $1 pods"
    kubectl get pods -n opa-system --no-headers | wc -l | xargs echo "  OPA: $1 pods"
    kubectl get pods -n vault-system --no-headers | wc -l | xargs echo "  Vault: $1 pods"
    
    # Infrastructure as Code
    echo "🏗️  Infrastructure as Code:"
    kubectl get pods -n argocd --no-headers | wc -l | xargs echo "  ArgoCD: $1 pods"
    
    # Monitoring & Logging
    echo "📊 Monitoring & Logging:"
    kubectl get pods -n monitoring --no-headers | wc -l | xargs echo "  Monitoring: $1 pods"
    kubectl get pods -n logging --no-headers | wc -l | xargs echo "  Logging: $1 pods"
    
    # Backup & Recovery
    echo "💾 Backup & Recovery:"
    kubectl get pods -n backup --no-headers | wc -l | xargs echo "  Backup: $1 pods"
    
    echo
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                    Access Information                        ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo
    
    # Get service URLs
    echo "Web Dashboard:"
    kubectl get svc -n default -l app=web-dashboard -o jsonpath='{.items[0].status.loadBalancer.ingress[0].ip}' 2>/dev/null | xargs echo "  http://$1:8080" || echo "  Not available"
    
    echo "ArgoCD:"
    kubectl get svc -n argocd argocd-server -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null | xargs echo "  http://$1:80" || echo "  Not available"
    
    echo "Grafana:"
    kubectl get svc -n monitoring -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].status.loadBalancer.ingress[0].ip}' 2>/dev/null | xargs echo "  http://$1:3000" || echo "  Not available"
    
    echo "Vault:"
    kubectl get svc -n vault-system vault -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null | xargs echo "  http://$1:8200" || echo "  Not available"
    
    echo
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                    Next Steps                               ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo
    
    echo "1. Access the web dashboard to manage your infrastructure"
    echo "2. Use ArgoCD for GitOps deployment management"
    echo "3. Monitor system health through Grafana dashboards"
    echo "4. Configure security policies in Falco and OPA"
    echo "5. Set up backup schedules and disaster recovery procedures"
    echo "6. Deploy applications using the provided templates"
    echo
}

cleanup_system() {
    log_warning "Cleaning up complete system..."
    
    read -p "Are you sure you want to remove ALL infrastructure? (type 'yes' to confirm): " confirm
    if [ "$confirm" != "yes" ]; then
        log_info "Cleanup cancelled by user"
        return
    fi
    
    log_step "Removing applications..."
    kubectl delete -f examples/ --ignore-not-found=true
    kubectl delete -f templates/ --ignore-not-found=true
    
    log_step "Removing backup infrastructure..."
    kubectl delete -f manifests/backup-recovery.yaml --ignore-not-found=true
    
    log_step "Removing monitoring and logging..."
    kubectl delete -f manifests/monitoring.yaml --ignore-not-found=true
    kubectl delete -f manifests/logging.yaml --ignore-not-found=true
    
    log_step "Removing security infrastructure..."
    cd security-compliance
    ./scripts/deploy-security.sh cleanup
    cd ..
    
    log_step "Removing networking infrastructure..."
    cd networking-loadbalancing
    ./scripts/deploy-loadbalancer.sh cleanup
    kubectl delete -f pxe-config.yaml --ignore-not-found=true
    cd ..
    
    log_step "Removing infrastructure as code..."
    cd infrastructure-as-code
    ./scripts/deploy-infrastructure.sh cleanup
    cd ..
    
    log_step "Removing core infrastructure..."
    kubectl delete -f manifests/web-ui.yaml --ignore-not-found=true
    kubectl delete -f manifests/storage-classes.yaml --ignore-not-found=true
    kubectl delete -f manifests/namespace.yaml --ignore-not-found=true
    
    log_success "Complete system cleanup completed"
}

# Main deployment function
deploy_system() {
    log_info "Starting complete system deployment..."
    
    for component in "${DEPLOYMENT_ORDER[@]}"; do
        case $component in
            "core-infrastructure")
                deploy_core_infrastructure
                ;;
            "networking-loadbalancing")
                deploy_networking_loadbalancing
                ;;
            "security-compliance")
                deploy_security_compliance
                ;;
            "infrastructure-as-code")
                deploy_infrastructure_as_code
                ;;
            "monitoring-logging")
                deploy_monitoring_logging
                ;;
            "backup-recovery")
                deploy_backup_recovery
                ;;
            "applications")
                deploy_applications
                ;;
        esac
        
        # Wait between components
        sleep 10
    done
    
    log_success "Complete system deployment finished!"
}

# Main script
main() {
    print_banner
    
    case "${1:-deploy}" in
        "deploy")
            check_prerequisites
            validate_environment
            deploy_system
            verify_deployment
            show_system_status
            log_success "Sovereign Cloud Infrastructure deployment completed successfully!"
            ;;
        "verify")
            verify_deployment
            show_system_status
            ;;
        "cleanup")
            cleanup_system
            ;;
        "status")
            show_system_status
            ;;
        "test")
            check_prerequisites
            validate_environment
            log_success "System test completed - all prerequisites satisfied"
            ;;
        *)
            echo "Usage: $0 {deploy|verify|cleanup|status|test}"
            echo "  deploy - Deploy complete system (default)"
            echo "  verify - Verify deployment"
            echo "  cleanup - Remove complete system"
            echo "  status - Show system status"
            echo "  test   - Test prerequisites and environment"
            exit 1
            ;;
    esac
}

# Handle script arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
