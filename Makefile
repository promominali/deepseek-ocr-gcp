.PHONY: help setup install run test lint clean build push deploy deploy-all logs describe delete

# Configuration
PROJECT_ID ?= $(shell gcloud config get-value project 2>/dev/null)
REGION ?= us-central1
SERVICE_NAME ?= deepseek-ocr
IMAGE_NAME ?= gcr.io/$(PROJECT_ID)/$(SERVICE_NAME)
PYTHON ?= python3

# Colors for output
GREEN := \033[0;32m
YELLOW := \033[0;33m
RED := \033[0;31m
NC := \033[0m # No Color

##@ Help
help: ## Display this help message
	@awk 'BEGIN {FS = ":.*##"; printf "\n${GREEN}DeepSeek-OCR Document Processor${NC}\n\nUsage:\n  make ${YELLOW}<target>${NC}\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  ${YELLOW}%-15s${NC} %s\n", $$1, $$2 } /^##@/ { printf "\n${GREEN}%s${NC}\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

##@ Local Development
setup: ## Create virtual environment and install dependencies
	@echo "$(GREEN)Creating virtual environment...$(NC)"
	$(PYTHON) -m venv venv
	@echo "$(GREEN)Activating venv and installing dependencies...$(NC)"
	. venv/bin/activate && pip install --upgrade pip && pip install -r requirements.txt
	@echo "$(GREEN)Setup complete! Run 'source venv/bin/activate' to activate$(NC)"

install: ## Install dependencies (assumes venv is activated)
	@echo "$(GREEN)Installing dependencies...$(NC)"
	pip install --upgrade pip
	pip install -r requirements.txt
	@echo "$(YELLOW)Note: For GPU support, run: pip install flash-attn==2.7.3 --no-build-isolation$(NC)"

run: ## Run the Streamlit app locally
	@echo "$(GREEN)Starting Streamlit app...$(NC)"
	streamlit run app.py --server.port=8501

run-docker: build ## Build and run Docker container locally
	@echo "$(GREEN)Running Docker container locally...$(NC)"
	docker run -p 8080:8080 --gpus all $(IMAGE_NAME):latest

##@ Code Quality
lint: ## Run linting checks
	@echo "$(GREEN)Running linting...$(NC)"
	-ruff check app.py
	-black --check app.py

format: ## Format code with black
	@echo "$(GREEN)Formatting code...$(NC)"
	-black app.py

##@ Docker
build: ## Build Docker image
	@echo "$(GREEN)Building Docker image...$(NC)"
	docker build -t $(IMAGE_NAME):latest .
	@echo "$(GREEN)Build complete: $(IMAGE_NAME):latest$(NC)"

push: build ## Build and push Docker image to GCR
	@echo "$(GREEN)Configuring Docker for GCR...$(NC)"
	gcloud auth configure-docker --quiet
	@echo "$(GREEN)Pushing image to GCR...$(NC)"
	docker push $(IMAGE_NAME):latest
	@echo "$(GREEN)Push complete!$(NC)"

##@ GCP Setup
gcp-auth: ## Authenticate with Google Cloud
	@echo "$(GREEN)Authenticating with Google Cloud...$(NC)"
	gcloud auth login
	gcloud auth application-default login

gcp-setup: ## Enable required GCP APIs
	@echo "$(GREEN)Enabling required APIs...$(NC)"
	gcloud services enable run.googleapis.com
	gcloud services enable containerregistry.googleapis.com
	gcloud services enable cloudbuild.googleapis.com
	@echo "$(GREEN)APIs enabled!$(NC)"

gcp-project: ## Show current GCP project
	@echo "$(GREEN)Current project: $(PROJECT_ID)$(NC)"
	@echo "$(GREEN)Current region: $(REGION)$(NC)"

##@ Deployment
deploy: push ## Build, push, and deploy to Cloud Run with GPU
	@echo "$(GREEN)Deploying to Cloud Run with GPU...$(NC)"
	gcloud run deploy $(SERVICE_NAME) \
		--image=$(IMAGE_NAME):latest \
		--region=$(REGION) \
		--platform=managed \
		--allow-unauthenticated \
		--gpu=1 \
		--gpu-type=nvidia-l4 \
		--memory=16Gi \
		--cpu=4 \
		--timeout=600 \
		--concurrency=1 \
		--min-instances=0 \
		--max-instances=3 \
		--set-env-vars="HF_HOME=/app/.cache/huggingface"
	@echo "$(GREEN)Deployment complete!$(NC)"
	@make url

deploy-cloud-build: ## Deploy using Cloud Build (CI/CD)
	@echo "$(GREEN)Submitting to Cloud Build...$(NC)"
	gcloud builds submit --config=cloudbuild.yaml
	@echo "$(GREEN)Cloud Build deployment complete!$(NC)"

deploy-all: gcp-setup deploy ## Full deployment: setup APIs + build + push + deploy

##@ Monitoring
url: ## Get the deployed service URL
	@echo "$(GREEN)Service URL:$(NC)"
	@gcloud run services describe $(SERVICE_NAME) --region=$(REGION) --format='value(status.url)' 2>/dev/null || echo "$(RED)Service not deployed yet$(NC)"

logs: ## View Cloud Run logs (last 50 entries)
	@echo "$(GREEN)Fetching logs...$(NC)"
	gcloud logging read "resource.type=cloud_run_revision AND resource.labels.service_name=$(SERVICE_NAME)" \
		--limit=50 \
		--format="table(timestamp,severity,textPayload)"

logs-stream: ## Stream Cloud Run logs in real-time
	@echo "$(GREEN)Streaming logs (Ctrl+C to stop)...$(NC)"
	gcloud beta run services logs tail $(SERVICE_NAME) --region=$(REGION)

describe: ## Describe the deployed Cloud Run service
	@echo "$(GREEN)Service details:$(NC)"
	gcloud run services describe $(SERVICE_NAME) --region=$(REGION)

##@ Cleanup
clean: ## Remove local build artifacts and cache
	@echo "$(GREEN)Cleaning up...$(NC)"
	rm -rf __pycache__ .cache .pytest_cache
	rm -rf venv
	rm -rf *.egg-info dist build
	find . -type f -name "*.pyc" -delete
	find . -type d -name "__pycache__" -delete
	@echo "$(GREEN)Cleanup complete!$(NC)"

delete: ## Delete the Cloud Run service
	@echo "$(RED)Deleting Cloud Run service...$(NC)"
	gcloud run services delete $(SERVICE_NAME) --region=$(REGION) --quiet
	@echo "$(GREEN)Service deleted!$(NC)"

delete-image: ## Delete Docker images from GCR
	@echo "$(RED)Deleting images from GCR...$(NC)"
	-gcloud container images delete $(IMAGE_NAME):latest --quiet --force-delete-tags
	@echo "$(GREEN)Images deleted!$(NC)"

delete-all: delete delete-image ## Delete service and images

##@ Quick Commands
quick-start: setup ## Quick start for new developers
	@echo ""
	@echo "$(GREEN)========================================$(NC)"
	@echo "$(GREEN)Setup complete! Next steps:$(NC)"
	@echo "$(GREEN)========================================$(NC)"
	@echo "1. Activate venv:  source venv/bin/activate"
	@echo "2. Run locally:    make run"
	@echo "3. Deploy to GCP:  make deploy-all"
	@echo "$(GREEN)========================================$(NC)"

status: gcp-project url ## Show current status
	@echo ""
	@echo "$(GREEN)Service Status:$(NC)"
	@gcloud run services describe $(SERVICE_NAME) --region=$(REGION) --format='table(status.conditions.type,status.conditions.status)' 2>/dev/null || echo "$(YELLOW)Service not deployed$(NC)"
