#!/bin/bash

# HTML Application Deployment Script
# =================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to show usage
show_usage() {
    echo "Usage: $0 [COMMAND] [OPTIONS]"
    echo ""
    echo "Commands:"
    echo "  deploy <app-name> [html-file]  - Deploy HTML application"
    echo "  update <app-name> <html-file>  - Update existing HTML application"
    echo "  delete <app-name>              - Delete HTML application"
    echo "  status <app-name>              - Check application status"
    echo "  list                           - List all HTML applications"
    echo "  help                           - Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 deploy my-website"
    echo "  $0 deploy my-website /path/to/index.html"
    echo "  $0 update my-website /path/to/new-index.html"
    echo "  $0 status my-website"
    echo "  $0 delete my-website"
}

# Function to check if kubectl is available
check_kubectl() {
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectl is not installed or not in PATH"
        exit 1
    fi
}

# Function to create custom HTML ConfigMap
create_html_configmap() {
    local app_name=$1
    local html_file=$2
    
    if [ -n "$html_file" ] && [ -f "$html_file" ]; then
        print_status "Creating ConfigMap with custom HTML file: $html_file"
        kubectl create configmap ${app_name}-html-content --from-file=index.html="$html_file" --dry-run=client -o yaml | kubectl apply -f -
    else
        print_status "Using default HTML template"
        kubectl apply -f templates/simple-html-app.yaml
        return
    fi
}

# Function to deploy HTML application
deploy_html_app() {
    local app_name=$1
    local html_file=$2
    
    print_status "Deploying HTML application: $app_name"
    
    # Check if application already exists
    if kubectl get deployment "$app_name" &> /dev/null; then
        print_warning "Application $app_name already exists. Use 'update' command to modify it."
        return 1
    fi
    
    # Create namespace if it doesn't exist
    kubectl create namespace "$app_name" --dry-run=client -o yaml | kubectl apply -f -
    
    # Create HTML ConfigMap
    if [ -n "$html_file" ]; then
        create_html_configmap "$app_name" "$html_file"
    else
        print_status "Using default HTML template"
        kubectl apply -f templates/simple-html-app.yaml
    fi
    
    # Create deployment
    cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $app_name
  namespace: $app_name
  labels:
    app: $app_name
spec:
  replicas: 2
  selector:
    matchLabels:
      app: $app_name
  template:
    metadata:
      labels:
        app: $app_name
    spec:
      containers:
      - name: nginx
        image: nginx:alpine
        ports:
        - containerPort: 80
        volumeMounts:
        - name: html-content
          mountPath: /usr/share/nginx/html
        resources:
          requests:
            memory: "64Mi"
            cpu: "50m"
          limits:
            memory: "128Mi"
            cpu: "100m"
        livenessProbe:
          httpGet:
            path: /
            port: 80
          initialDelaySeconds: 30
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /
            port: 80
          initialDelaySeconds: 5
          periodSeconds: 5
      volumes:
      - name: html-content
        configMap:
          name: ${app_name}-html-content
EOF
    
    # Create service
    cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Service
metadata:
  name: ${app_name}-service
  namespace: $app_name
  labels:
    app: $app_name
spec:
  selector:
    app: $app_name
  ports:
  - port: 80
    targetPort: 80
  type: LoadBalancer
EOF
    
    print_success "HTML application '$app_name' deployed successfully!"
    print_status "Waiting for service to be ready..."
    
    # Wait for service to be ready
    kubectl wait --for=condition=available deployment/$app_name -n $app_name --timeout=300s
    
    # Get service URL
    local service_url=$(kubectl get service ${app_name}-service -n $app_name -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Pending...")
    
    if [ "$service_url" != "Pending..." ]; then
        print_success "Your HTML page is available at: http://$service_url"
    else
        print_status "Service is being provisioned. Check status with: $0 status $app_name"
    fi
}

# Function to update HTML application
update_html_app() {
    local app_name=$1
    local html_file=$2
    
    if [ -z "$html_file" ]; then
        print_error "HTML file path is required for update"
        exit 1
    fi
    
    if [ ! -f "$html_file" ]; then
        print_error "HTML file not found: $html_file"
        exit 1
    fi
    
    print_status "Updating HTML application: $app_name"
    
    # Update ConfigMap
    kubectl create configmap ${app_name}-html-content --from-file=index.html="$html_file" --dry-run=client -o yaml | kubectl apply -f -
    
    # Restart deployment to pick up new content
    kubectl rollout restart deployment/$app_name -n $app_name
    
    print_success "HTML application '$app_name' updated successfully!"
    print_status "Waiting for rollout to complete..."
    
    kubectl rollout status deployment/$app_name -n $app_name
}

# Function to delete HTML application
delete_html_app() {
    local app_name=$1
    
    print_status "Deleting HTML application: $app_name"
    
    kubectl delete namespace "$app_name" --ignore-not-found=true
    
    print_success "HTML application '$app_name' deleted successfully!"
}

# Function to check application status
check_app_status() {
    local app_name=$1
    
    print_status "Checking status of HTML application: $app_name"
    
    echo ""
    echo "=== Deployment Status ==="
    kubectl get deployment "$app_name" -n "$app_name" 2>/dev/null || echo "Deployment not found"
    
    echo ""
    echo "=== Pod Status ==="
    kubectl get pods -n "$app_name" -l app="$app_name" 2>/dev/null || echo "No pods found"
    
    echo ""
    echo "=== Service Status ==="
    kubectl get service -n "$app_name" 2>/dev/null || echo "No services found"
    
    echo ""
    echo "=== Service URL ==="
    local service_url=$(kubectl get service ${app_name}-service -n $app_name -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Not available yet")
    echo "URL: http://$service_url"
}

# Function to list all HTML applications
list_html_apps() {
    print_status "Listing all HTML applications:"
    
    local namespaces=$(kubectl get namespaces -o jsonpath='{.items[*].metadata.name}' | tr ' ' '\n' | grep -E 'html|web|app' || echo "")
    
    if [ -z "$namespaces" ]; then
        echo "No HTML applications found."
        return
    fi
    
    for ns in $namespaces; do
        echo ""
        echo "=== Application: $ns ==="
        kubectl get deployment,service -n "$ns" 2>/dev/null || echo "No resources found"
    done
}

# Main script logic
main() {
    check_kubectl
    
    case "${1:-}" in
        "deploy")
            if [ -z "${2:-}" ]; then
                print_error "Application name is required"
                show_usage
                exit 1
            fi
            deploy_html_app "$2" "${3:-}"
            ;;
        "update")
            if [ -z "${2:-}" ] || [ -z "${3:-}" ]; then
                print_error "Application name and HTML file are required"
                show_usage
                exit 1
            fi
            update_html_app "$2" "$3"
            ;;
        "delete")
            if [ -z "${2:-}" ]; then
                print_error "Application name is required"
                show_usage
                exit 1
            fi
            delete_html_app "$2"
            ;;
        "status")
            if [ -z "${2:-}" ]; then
                print_error "Application name is required"
                show_usage
                exit 1
            fi
            check_app_status "$2"
            ;;
        "list")
            list_html_apps
            ;;
        "help"|"-h"|"--help")
            show_usage
            ;;
        "")
            show_usage
            ;;
        *)
            print_error "Unknown command: $1"
            show_usage
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@" 