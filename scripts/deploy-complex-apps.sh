#!/bin/bash

# Complex Applications Deployment Script
# ====================================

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
    echo "  deploy-backend    - Deploy backend API server"
    echo "  deploy-storage    - Deploy storage application"
    echo "  deploy-all        - Deploy both applications"
    echo "  status            - Check status of all applications"
    echo "  get-urls          - Get URLs for all applications"
    echo "  delete-backend    - Delete backend application"
    echo "  delete-storage    - Delete storage application"
    echo "  delete-all        - Delete all applications"
    echo "  help              - Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 deploy-all"
    echo "  $0 status"
    echo "  $0 get-urls"
}

# Function to check if kubectl is available
check_kubectl() {
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectl is not installed or not in PATH"
        exit 1
    fi
}

# Function to deploy backend API
deploy_backend() {
    print_status "Deploying Backend API Server..."
    
    # Create namespace
    kubectl create namespace backend-api --dry-run=client -o yaml | kubectl apply -f -
    
    # Build and deploy backend API
    print_status "Building backend API Docker image..."
    
    # Create deployment
    cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend-api
  namespace: backend-api
  labels:
    app: backend-api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: backend-api
  template:
    metadata:
      labels:
        app: backend-api
    spec:
      containers:
      - name: api
        image: node:18-alpine
        ports:
        - containerPort: 3000
        env:
        - name: NODE_ENV
          value: "production"
        - name: PORT
          value: "3000"
        workingDir: /app
        command: ["sh", "-c"]
        args:
        - |
          npm install express cors helmet morgan dotenv
          node -e "
          const express = require('express');
          const cors = require('cors');
          const helmet = require('helmet');
          const morgan = require('morgan');
          
          const app = express();
          const PORT = process.env.PORT || 3000;
          
          app.use(helmet());
          app.use(cors());
          app.use(morgan('combined'));
          app.use(express.json());
          
          let users = [
            { id: 1, name: 'John Doe', email: 'john@example.com', role: 'admin' },
            { id: 2, name: 'Jane Smith', email: 'jane@example.com', role: 'user' },
            { id: 3, name: 'Bob Johnson', email: 'bob@example.com', role: 'user' }
          ];
          
          let posts = [
            { id: 1, title: 'First Post', content: 'This is the first post', authorId: 1, createdAt: new Date() },
            { id: 2, title: 'Second Post', content: 'This is the second post', authorId: 2, createdAt: new Date() }
          ];
          
          app.get('/health', (req, res) => {
            res.status(200).json({
              status: 'healthy',
              timestamp: new Date().toISOString(),
              uptime: process.uptime(),
              environment: process.env.NODE_ENV || 'development'
            });
          });
          
          app.get('/api/users', (req, res) => {
            res.json({
              success: true,
              data: users,
              count: users.length
            });
          });
          
          app.get('/api/posts', (req, res) => {
            res.json({
              success: true,
              data: posts,
              count: posts.length
            });
          });
          
          app.get('/api/analytics', (req, res) => {
            res.json({
              success: true,
              data: {
                users: { total: users.length, admins: users.filter(u => u.role === 'admin').length },
                posts: { total: posts.length },
                system: { uptime: process.uptime(), environment: process.env.NODE_ENV || 'development' }
              }
            });
          });
          
          app.get('/', (req, res) => {
            res.json({
              success: true,
              message: 'Backend API Server for Sovereign Cloud',
              version: '1.0.0',
              endpoints: {
                health: '/health',
                users: '/api/users',
                posts: '/api/posts',
                analytics: '/api/analytics'
              },
              timestamp: new Date().toISOString()
            });
          });
          
          app.listen(PORT, () => {
            console.log(\`🚀 Backend API Server running on port \${PORT}\`);
          });
          "
        resources:
          requests:
            memory: "256Mi"
            cpu: "250m"
          limits:
            memory: "512Mi"
            cpu: "500m"
        livenessProbe:
          httpGet:
            path: /health
            port: 3000
          initialDelaySeconds: 30
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /health
            port: 3000
          initialDelaySeconds: 5
          periodSeconds: 5
EOF
    
    # Create service
    cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Service
metadata:
  name: backend-service
  namespace: backend-api
  labels:
    app: backend-api
spec:
  selector:
    app: backend-api
  ports:
  - port: 80
    targetPort: 3000
  type: LoadBalancer
EOF
    
    print_success "Backend API Server deployed successfully!"
}

# Function to deploy storage application
deploy_storage() {
    print_status "Deploying Storage Application..."
    
    # Create namespace
    kubectl create namespace storage-app --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy storage application
    kubectl apply -f examples/storage-app/storage-deployment.yaml
    
    print_success "Storage Application deployed successfully!"
}

# Function to deploy all applications
deploy_all() {
    print_status "Deploying all applications..."
    deploy_backend
    deploy_storage
    print_success "All applications deployed successfully!"
}

# Function to check status
check_status() {
    print_status "Checking application status..."
    
    echo ""
    echo "=== Backend API Status ==="
    kubectl get pods,services -n backend-api 2>/dev/null || echo "Backend API not deployed"
    
    echo ""
    echo "=== Storage App Status ==="
    kubectl get pods,services -n storage-app 2>/dev/null || echo "Storage App not deployed"
    
    echo ""
    echo "=== HTML App Status ==="
    kubectl get pods,services -n my-website 2>/dev/null || echo "HTML App not deployed"
}

# Function to get URLs
get_urls() {
    print_status "Getting application URLs..."
    
    echo ""
    echo "=== Application URLs ==="
    
    # Backend API URL
    local backend_url=$(kubectl get service backend-service -n backend-api -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Pending...")
    echo "Backend API: http://$backend_url"
    
    # Storage App URLs
    local storage_api_url=$(kubectl get service storage-service -n storage-app -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Pending...")
    echo "Storage API: http://$storage_api_url:9000"
    echo "Storage Console: http://$storage_api_url:9001"
    
    # HTML App URL
    local html_url=$(kubectl get service my-website-service -n my-website -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Pending...")
    echo "HTML App: http://$html_url"
    
    echo ""
    echo "=== Minikube Service URLs ==="
    echo "To access services in minikube, use:"
    echo "Backend API: minikube service backend-service -n backend-api"
    echo "Storage App: minikube service storage-service -n storage-app"
    echo "HTML App: minikube service my-website-service -n my-website"
}

# Function to delete applications
delete_backend() {
    print_status "Deleting Backend API..."
    kubectl delete namespace backend-api --ignore-not-found=true
    print_success "Backend API deleted successfully!"
}

delete_storage() {
    print_status "Deleting Storage Application..."
    kubectl delete namespace storage-app --ignore-not-found=true
    print_success "Storage Application deleted successfully!"
}

delete_all() {
    print_status "Deleting all applications..."
    delete_backend
    delete_storage
    print_success "All applications deleted successfully!"
}

# Main script logic
main() {
    check_kubectl
    
    case "${1:-}" in
        "deploy-backend")
            deploy_backend
            ;;
        "deploy-storage")
            deploy_storage
            ;;
        "deploy-all")
            deploy_all
            ;;
        "status")
            check_status
            ;;
        "get-urls")
            get_urls
            ;;
        "delete-backend")
            delete_backend
            ;;
        "delete-storage")
            delete_storage
            ;;
        "delete-all")
            delete_all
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