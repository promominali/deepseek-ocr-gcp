# DeepSeek-OCR Document Processor

A Streamlit-based web application for OCR processing of PDF documents using the [DeepSeek-OCR](https://huggingface.co/deepseek-ai/DeepSeek-OCR) model, deployed on Google Cloud Run with GPU support.

## Features

- **PDF Upload**: Upload PDF documents containing text and images
- **Advanced OCR**: Powered by DeepSeek-OCR (3B parameter vision-language model)
- **Multiple Export Formats**: Download results in:
  - Plain Text (.txt)
  - PDF (.pdf)
  - Microsoft Word (.docx)
  - HTML (.html)
  - Markdown (.md)
- **OCR Modes**:
  - Convert to Markdown (best for structured documents)
  - Free OCR (general text extraction)
  - Basic OCR (simple text extraction)

## Architecture

```
┌─────────────────┐     ┌──────────────────┐     ┌─────────────────┐
│   User Browser  │────▶│  Cloud Run       │────▶│  DeepSeek-OCR   │
│   (Streamlit)   │◀────│  (with L4 GPU)   │◀────│  Model          │
└─────────────────┘     └──────────────────┘     └─────────────────┘
```

## GCP Deployment Options Comparison

| Option | Pros | Cons | Cost/Hour |
|--------|------|------|-----------|
| **Cloud Run (GPU)** ✅ | Serverless, auto-scaling, pay-per-use | Cold start ~30-60s | ~$0.50 |
| GKE with GPU | Full control, production-ready | Complex setup, K8s expertise needed | ~$1-2+ |
| Compute Engine | Any GPU type, persistent | Manual scaling, always-on cost | ~$0.70-2.50 |
| Vertex AI | Managed ML infra, monitoring | Complex setup, vendor lock-in | ~$1.50+ |

**Recommended: Cloud Run with GPU** - Best balance of simplicity, cost, and scalability.

## Prerequisites

- Google Cloud Platform account with billing enabled
- [Google Cloud SDK](https://cloud.google.com/sdk/docs/install) installed
- [Docker](https://docs.docker.com/get-docker/) installed
- Python 3.11+ (for local development)

## Quick Start

### 1. Clone and Configure

```bash
# Clone the repository
git clone https://github.com/YOUR_USERNAME/deepseek-ocr-gcp.git
cd deepseek-ocr-gcp

# Set your GCP project
gcloud config set project YOUR_PROJECT_ID
gcloud auth login
```

### 2. Deploy to Cloud Run

```bash
# Make deploy script executable
chmod +x deploy.sh

# Deploy (this will take 10-15 minutes for first build)
./deploy.sh
```

### 3. Access the Application

After deployment, you'll receive a URL like:
```
https://deepseek-ocr-XXXXX-uc.a.run.app
```

## Local Development

### Setup

```bash
# Create virtual environment
python -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# For GPU support (requires CUDA 11.8)
pip install flash-attn==2.7.3 --no-build-isolation
```

### Run Locally

```bash
streamlit run app.py
```

The app will be available at `http://localhost:8501`

**Note**: Local development without a GPU will fall back to CPU mode (slower but functional).

## Deployment Options

### Option 1: Manual Deployment (deploy.sh)

```bash
# Set environment variables (optional)
export PROJECT_ID=your-project-id
export REGION=us-central1

# Run deployment
./deploy.sh
```

### Option 2: Cloud Build (CI/CD)

```bash
# Submit build to Cloud Build
gcloud builds submit --config=cloudbuild.yaml
```

### Option 3: Terraform (Infrastructure as Code)

For production deployments, consider using Terraform. See the `terraform/` directory (if applicable) or create your own configuration.

## Configuration

### Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `PROJECT_ID` | GCP Project ID | Auto-detected |
| `REGION` | GCP Region | `us-central1` |
| `HF_HOME` | Hugging Face cache directory | `/app/.cache/huggingface` |

### Cloud Run Settings

| Setting | Value | Notes |
|---------|-------|-------|
| GPU | 1x NVIDIA L4 | 24GB VRAM, sufficient for 3B model |
| Memory | 16 GB | Model requires ~7GB |
| CPU | 4 vCPU | For PDF processing |
| Timeout | 600s | Large PDFs may take time |
| Concurrency | 1 | GPU is single-threaded |
| Min Instances | 0 | Scale to zero when idle |
| Max Instances | 3 | Adjust based on expected load |

## Cost Estimation

| Usage Pattern | Estimated Monthly Cost |
|---------------|----------------------|
| Light (10 hrs/month) | ~$5-10 |
| Medium (100 hrs/month) | ~$50-100 |
| Heavy (500 hrs/month) | ~$250-500 |

*Costs include Cloud Run GPU compute. Storage and network costs are additional.*

## Project Structure

```
deepseek-ocr-gcp/
├── app.py              # Main Streamlit application
├── requirements.txt    # Python dependencies
├── Dockerfile          # Container configuration
├── deploy.sh           # Manual deployment script
├── cloudbuild.yaml     # Cloud Build configuration
├── .gitignore          # Git ignore rules
└── README.md           # This file
```

## API Usage (Optional)

The Streamlit app can be extended with a REST API. For programmatic access, consider adding a FastAPI endpoint:

```python
# Example: Add to app.py or create api.py
from fastapi import FastAPI, UploadFile
app = FastAPI()

@app.post("/ocr")
async def process_document(file: UploadFile):
    # Process and return results
    pass
```

## Troubleshooting

### Common Issues

1. **Cold Start Timeout**
   - First request after idle period takes 1-2 minutes
   - Solution: Set `min-instances=1` (increases cost)

2. **Out of Memory**
   - Large PDFs with many pages may OOM
   - Solution: Increase memory or process pages in batches

3. **Model Download Failed**
   - Hugging Face rate limiting
   - Solution: Use HF_TOKEN environment variable with your token

4. **GPU Not Available**
   - Cloud Run GPU is in limited regions
   - Solution: Use `us-central1`, `europe-west4`, or `asia-east1`

### Logs

```bash
# View Cloud Run logs
gcloud logging read "resource.type=cloud_run_revision AND resource.labels.service_name=deepseek-ocr" --limit=50
```

## Model Information

- **Model**: [deepseek-ai/DeepSeek-OCR](https://huggingface.co/deepseek-ai/DeepSeek-OCR)
- **Size**: ~6.68 GB
- **Parameters**: 3B
- **License**: MIT
- **Capabilities**: Document-to-markdown conversion, text extraction, table recognition

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [DeepSeek](https://github.com/deepseek-ai/DeepSeek-OCR) for the OCR model
- [Streamlit](https://streamlit.io/) for the web framework
- [Google Cloud](https://cloud.google.com/) for the infrastructure

---

**Note**: This application is for demonstration purposes. For production use, consider adding authentication, rate limiting, and additional security measures.
