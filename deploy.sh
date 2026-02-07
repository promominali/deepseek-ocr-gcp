#!/bin/bash
# DeepSeek-OCR Deployment Script for Google Cloud Run with GPU
# 
# Prerequisites:
# - Google Cloud SDK (gcloud) installed and configured
# - Docker installed
# - Authenticated with: gcloud auth login
# - Project configured with: gcloud config set project YOUR_PROJECT_ID

set -e

# Configuration
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project)}"
REGION="${REGION:-us-central1}"
SERVICE_NAME="deepseek-ocr"
IMAGE_NAME="gcr.io/${PROJECT_ID}/${SERVICE_NAME}"

echo "============================================"
echo "DeepSeek-OCR Cloud Run Deployment"
echo "============================================"
echo "Project: ${PROJECT_ID}"
echo "Region: ${REGION}"
echo "Service: ${SERVICE_NAME}"
echo "============================================"

# Check if project is set
if [ -z "$PROJECT_ID" ] || [ "$PROJECT_ID" == "(unset)" ]; then
    echo "Error: No project ID set. Run: gcloud config set project YOUR_PROJECT_ID"
    exit 1
fi

# Enable required APIs
echo "Enabling required APIs..."
gcloud services enable run.googleapis.com containerregistry.googleapis.com cloudbuild.googleapis.com

# Build the Docker image
echo "Building Docker image..."
docker build -t "${IMAGE_NAME}:latest" .

# Push to Google Container Registry
echo "Pushing image to GCR..."
docker push "${IMAGE_NAME}:latest"

# Deploy to Cloud Run with GPU
echo "Deploying to Cloud Run with GPU..."
gcloud run deploy ${SERVICE_NAME} \
    --image="${IMAGE_NAME}:latest" \
    --region="${REGION}" \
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

# Get the service URL
SERVICE_URL=$(gcloud run services describe ${SERVICE_NAME} --region=${REGION} --format='value(status.url)')

echo "============================================"
echo "Deployment Complete!"
echo "============================================"
echo "Service URL: ${SERVICE_URL}"
echo ""
echo "Note: First request may take 1-2 minutes due to cold start and model loading."
echo "============================================"
