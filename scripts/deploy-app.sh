#!/bin/bash

# Sovereign Cloud Infrastructure - Application Deployment Script
# ===========================================================

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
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

# Function to check if kubectl is available
check_kubectl() {
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl is not installed or not in PATH"
        exit 1
    fi
}

# Function to list available templates
list_templates() {
    log_info "Available application templates:"
    echo ""
    echo "1.  web-app-nginx      - Simple web server (Nginx)"
    echo "2.  react-app          - React web application"
    echo "3.  nodejs-api         - Node.js API service"
    echo "4.  postgres-db        - PostgreSQL database"
    echo "5.  redis-cache        - Redis cache server"
    echo "6.  minio-storage      - S3-compatible object storage"
    echo "7.  wordpress          - WordPress with MySQL"
    echo "8.  monitoring         - Prometheus + Grafana"
    echo ""
}

# Function to deploy a template
deploy_template() {
    local template_name=$1
    local app_name=$2
    
    log_step "Deploying $template_name as $app_name..."
    
    # Create a temporary file with the template
    local temp_file=$(mktemp)
    
    case $template_name in
        "web-app-nginx")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: APP_NAME
spec:
  replicas: 3
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: nginx
        image: nginx:latest
        ports:
        - containerPort: 80
        resources:
          requests:
            memory: "128Mi"
            cpu: "100m"
          limits:
            memory: "256Mi"
            cpu: "200m"
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 80
    targetPort: 80
  type: LoadBalancer
EOF
            ;;
        "react-app")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: APP_NAME
spec:
  replicas: 3
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: react
        image: my-react-app:latest
        ports:
        - containerPort: 3000
        resources:
          requests:
            memory: "256Mi"
            cpu: "250m"
          limits:
            memory: "512Mi"
            cpu: "500m"
        env:
        - name: REACT_APP_API_URL
          value: "https://api.myapp.com"
        - name: NODE_ENV
          value: "production"
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 80
    targetPort: 3000
  type: LoadBalancer
EOF
            ;;
        "nodejs-api")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: APP_NAME
spec:
  replicas: 2
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: api
        image: my-nodejs-api:latest
        ports:
        - containerPort: 8080
        env:
        - name: NODE_ENV
          value: "production"
        - name: PORT
          value: "8080"
        resources:
          requests:
            memory: "512Mi"
            cpu: "500m"
          limits:
            memory: "1Gi"
            cpu: "1000m"
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 80
    targetPort: 8080
  type: LoadBalancer
EOF
            ;;
        "postgres-db")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: APP_NAME
spec:
  serviceName: APP_NAME
  replicas: 1
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: postgres
        image: postgres:13
        ports:
        - containerPort: 5432
        env:
        - name: POSTGRES_DB
          value: "myapp"
        - name: POSTGRES_USER
          value: "user"
        - name: POSTGRES_PASSWORD
          value: "password"
        volumeMounts:
        - name: postgres-storage
          mountPath: /var/lib/postgresql/data
        resources:
          requests:
            memory: "1Gi"
            cpu: "500m"
          limits:
            memory: "2Gi"
            cpu: "1000m"
  volumeClaimTemplates:
  - metadata:
      name: postgres-storage
    spec:
      accessModes: ["ReadWriteOnce"]
      storageClassName: longhorn-fast
      resources:
        requests:
          storage: 20Gi
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 5432
    targetPort: 5432
  type: ClusterIP
EOF
            ;;
        "redis-cache")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: APP_NAME
spec:
  replicas: 1
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: redis
        image: redis:6-alpine
        ports:
        - containerPort: 6379
        command:
        - redis-server
        - --appendonly
        - yes
        volumeMounts:
        - name: redis-storage
          mountPath: /data
        resources:
          requests:
            memory: "256Mi"
            cpu: "250m"
          limits:
            memory: "512Mi"
            cpu: "500m"
      volumes:
      - name: redis-storage
        persistentVolumeClaim:
          claimName: APP_NAME-pvc
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: APP_NAME-pvc
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn-fast
  resources:
    requests:
      storage: 5Gi
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 6379
    targetPort: 6379
  type: ClusterIP
EOF
            ;;
        "minio-storage")
            cat > "$temp_file" << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: APP_NAME
spec:
  replicas: 1
  selector:
    matchLabels:
      app: APP_NAME
  template:
    metadata:
      labels:
        app: APP_NAME
    spec:
      containers:
      - name: minio
        image: minio/minio:latest
        ports:
        - containerPort: 9000
        - containerPort: 9001
        command:
        - /usr/bin/docker-entrypoint.sh
        args:
        - server
        - /data
        - --console-address
        - ":9001"
        env:
        - name: MINIO_ROOT_USER
          value: "admin"
        - name: MINIO_ROOT_PASSWORD
          value: "password123"
        volumeMounts:
        - name: minio-storage
          mountPath: /data
        resources:
          requests:
            memory: "1Gi"
            cpu: "500m"
          limits:
            memory: "2Gi"
            cpu: "1000m"
      volumes:
      - name: minio-storage
        persistentVolumeClaim:
          claimName: APP_NAME-pvc
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: APP_NAME-pvc
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: longhorn-fast
  resources:
    requests:
      storage: 50Gi
---
apiVersion: v1
kind: Service
metadata:
  name: APP_NAME-service
spec:
  selector:
    app: APP_NAME
  ports:
  - port: 9000
    targetPort: 9000
    name: api
  - port: 9001
    targetPort: 9001
    name: console
  type: LoadBalancer
EOF
            ;;
        *)
            log_error "Unknown template: $template_name"
            exit 1
            ;;
    esac
    
    # Replace APP_NAME with actual app name
    sed -i "s/APP_NAME/$app_name/g" "$temp_file"
    
    # Apply the template
    kubectl apply -f "$temp_file"
    
    # Clean up
    rm "$temp_file"
    
    log_success "Application $app_name deployed successfully!"
    
    # Show next steps
    log_info "Next steps:"
    log_info "1. Check application status: kubectl get pods -l app=$app_name"
    log_info "2. Get application URL: kubectl get service $app_name-service"
    log_info "3. View logs: kubectl logs -l app=$app_name"
    log_info "4. Access web dashboard: https://dashboard.your-domain.com"
}

# Function to deploy custom application
deploy_custom() {
    local app_name=$1
    local image=$2
    local port=${3:-80}
    local replicas=${4:-3}
    
    log_step "Deploying custom application: $app_name"
    
    # Create deployment
    kubectl create deployment "$app_name" --image="$image" --replicas="$replicas" --port="$port"
    
    # Create service
    kubectl expose deployment "$app_name" --type=LoadBalancer --port=80 --target-port="$port"
    
    log_success "Custom application $app_name deployed successfully!"
    
    # Show next steps
    log_info "Next steps:"
    log_info "1. Check status: kubectl get deployment $app_name"
    log_info "2. Get URL: kubectl get service $app_name"
    log_info "3. View logs: kubectl logs deployment/$app_name"
}

# Function to show application status
show_status() {
    local app_name=$1
    
    log_info "Application Status for: $app_name"
    echo ""
    
    # Show deployment status
    kubectl get deployment "$app_name" 2>/dev/null || log_warning "Deployment not found"
    
    # Show service status
    kubectl get service "$app_name-service" 2>/dev/null || kubectl get service "$app_name" 2>/dev/null || log_warning "Service not found"
    
    # Show pod status
    kubectl get pods -l app="$app_name" 2>/dev/null || log_warning "Pods not found"
    
    # Show recent logs
    echo ""
    log_info "Recent logs:"
    kubectl logs -l app="$app_name" --tail=10 2>/dev/null || log_warning "No logs available"
}

# Function to delete application
delete_app() {
    local app_name=$1
    
    log_step "Deleting application: $app_name"
    
    # Delete deployment
    kubectl delete deployment "$app_name" 2>/dev/null || true
    
    # Delete service
    kubectl delete service "$app_name-service" 2>/dev/null || kubectl delete service "$app_name" 2>/dev/null || true
    
    # Delete PVC if exists
    kubectl delete pvc "$app_name-pvc" 2>/dev/null || true
    
    log_success "Application $app_name deleted successfully!"
}

# Function to scale application
scale_app() {
    local app_name=$1
    local replicas=$2
    
    log_step "Scaling application $app_name to $replicas replicas"
    
    kubectl scale deployment "$app_name" --replicas="$replicas"
    
    log_success "Application $app_name scaled to $replicas replicas!"
}

# Main function
main() {
    log_info "Sovereign Cloud Infrastructure - Application Deployment Tool"
    echo ""
    
    # Check prerequisites
    check_kubectl
    
    # Parse command line arguments
    case "${1:-}" in
        "list")
            list_templates
            ;;
        "deploy")
            if [[ $# -lt 3 ]]; then
                log_error "Usage: $0 deploy <template_name> <app_name>"
                echo ""
                log_info "Available templates:"
                list_templates
                exit 1
            fi
            deploy_template "$2" "$3"
            ;;
        "custom")
            if [[ $# -lt 3 ]]; then
                log_error "Usage: $0 custom <app_name> <image> [port] [replicas]"
                exit 1
            fi
            deploy_custom "$2" "$3" "${4:-80}" "${5:-3}"
            ;;
        "status")
            if [[ $# -lt 2 ]]; then
                log_error "Usage: $0 status <app_name>"
                exit 1
            fi
            show_status "$2"
            ;;
        "delete")
            if [[ $# -lt 2 ]]; then
                log_error "Usage: $0 delete <app_name>"
                exit 1
            fi
            delete_app "$2"
            ;;
        "scale")
            if [[ $# -lt 3 ]]; then
                log_error "Usage: $0 scale <app_name> <replicas>"
                exit 1
            fi
            scale_app "$2" "$3"
            ;;
        "help"|"-h"|"--help"|"")
            echo "Usage: $0 <command> [options]"
            echo ""
            echo "Commands:"
            echo "  list                    - List available templates"
            echo "  deploy <template> <app> - Deploy application from template"
            echo "  custom <app> <image>    - Deploy custom application"
            echo "  status <app>            - Show application status"
            echo "  delete <app>            - Delete application"
            echo "  scale <app> <replicas>  - Scale application"
            echo "  help                    - Show this help"
            echo ""
            echo "Examples:"
            echo "  $0 list"
            echo "  $0 deploy web-app-nginx my-website"
            echo "  $0 custom my-app nginx:latest"
            echo "  $0 status my-website"
            echo "  $0 scale my-website 5"
            echo "  $0 delete my-website"
            echo ""
            log_info "For more help, visit: https://dashboard.your-domain.com"
            ;;
        *)
            log_error "Unknown command: $1"
            echo "Use '$0 help' for usage information"
            exit 1
            ;;
    esac
}

# Run main function
main "$@" 