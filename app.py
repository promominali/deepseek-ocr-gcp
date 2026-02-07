"""
DeepSeek-OCR Document Processor
A Streamlit application for OCR processing of PDF documents using DeepSeek-OCR model.
Supports export to multiple formats: TXT, PDF, DOCX, HTML, Markdown
"""

import os
import io
import tempfile
from pathlib import Path
from typing import Optional

import streamlit as st
from PIL import Image
import pdf2image
import torch
from transformers import AutoModel, AutoTokenizer

# Document conversion libraries
from fpdf import FPDF
from docx import Document
from docx.shared import Inches
import markdown

# Configuration
MODEL_NAME = "deepseek-ai/DeepSeek-OCR"
SUPPORTED_FORMATS = ["txt", "pdf", "docx", "html", "md"]


@st.cache_resource
def load_model():
    """Load the DeepSeek-OCR model and tokenizer."""
    try:
        tokenizer = AutoTokenizer.from_pretrained(
            MODEL_NAME, 
            trust_remote_code=True
        )
        
        # Check if CUDA is available
        if torch.cuda.is_available():
            model = AutoModel.from_pretrained(
                MODEL_NAME,
                _attn_implementation='flash_attention_2',
                trust_remote_code=True,
                use_safetensors=True
            )
            model = model.eval().cuda().to(torch.bfloat16)
        else:
            # CPU fallback (slower but works for testing)
            model = AutoModel.from_pretrained(
                MODEL_NAME,
                trust_remote_code=True,
                use_safetensors=True
            )
            model = model.eval()
        
        return model, tokenizer
    except Exception as e:
        st.error(f"Error loading model: {e}")
        return None, None


def pdf_to_images(pdf_file) -> list[Image.Image]:
    """Convert PDF pages to PIL Images."""
    with tempfile.NamedTemporaryFile(delete=False, suffix=".pdf") as tmp_file:
        tmp_file.write(pdf_file.read())
        tmp_path = tmp_file.name
    
    try:
        images = pdf2image.convert_from_path(
            tmp_path,
            dpi=200,
            fmt='PNG'
        )
        return images
    finally:
        os.unlink(tmp_path)


def process_image(model, tokenizer, image: Image.Image, prompt_type: str = "markdown") -> str:
    """Process a single image with DeepSeek-OCR."""
    prompts = {
        "markdown": "<image>\n<|grounding|>Convert the document to markdown.",
        "free_ocr": "<image>\nFree OCR.",
        "ocr": "<image>\n<|grounding|>OCR this image."
    }
    
    prompt = prompts.get(prompt_type, prompts["markdown"])
    
    with tempfile.NamedTemporaryFile(delete=False, suffix=".png") as tmp_file:
        image.save(tmp_file.name)
        tmp_path = tmp_file.name
    
    try:
        with tempfile.TemporaryDirectory() as output_dir:
            result = model.infer(
                tokenizer,
                prompt=prompt,
                image_file=tmp_path,
                output_path=output_dir,
                base_size=1024,
                image_size=768,
                crop_mode=True,
                save_results=False
            )
            return result if isinstance(result, str) else str(result)
    finally:
        os.unlink(tmp_path)


def convert_to_txt(text: str) -> bytes:
    """Convert text to TXT format."""
    return text.encode('utf-8')


def convert_to_pdf(text: str) -> bytes:
    """Convert text to PDF format."""
    pdf = FPDF()
    pdf.add_page()
    pdf.set_auto_page_break(auto=True, margin=15)
    pdf.set_font("Helvetica", size=11)
    
    # Handle Unicode characters
    for line in text.split('\n'):
        try:
            pdf.multi_cell(0, 10, line)
        except Exception:
            # Fallback for problematic characters
            safe_line = line.encode('latin-1', 'replace').decode('latin-1')
            pdf.multi_cell(0, 10, safe_line)
    
    return bytes(pdf.output())


def convert_to_docx(text: str) -> bytes:
    """Convert text to DOCX format."""
    doc = Document()
    doc.add_heading('OCR Result', 0)
    
    for paragraph in text.split('\n\n'):
        if paragraph.strip():
            doc.add_paragraph(paragraph)
    
    buffer = io.BytesIO()
    doc.save(buffer)
    buffer.seek(0)
    return buffer.read()


def convert_to_html(text: str) -> bytes:
    """Convert text (markdown) to HTML format."""
    html_content = markdown.markdown(text, extensions=['tables', 'fenced_code'])
    
    full_html = f"""<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>OCR Result</title>
    <style>
        body {{
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            max-width: 800px;
            margin: 0 auto;
            padding: 20px;
            line-height: 1.6;
        }}
        table {{
            border-collapse: collapse;
            width: 100%;
            margin: 1em 0;
        }}
        th, td {{
            border: 1px solid #ddd;
            padding: 8px;
            text-align: left;
        }}
        th {{
            background-color: #f2f2f2;
        }}
        code {{
            background-color: #f4f4f4;
            padding: 2px 6px;
            border-radius: 3px;
        }}
        pre {{
            background-color: #f4f4f4;
            padding: 15px;
            border-radius: 5px;
            overflow-x: auto;
        }}
    </style>
</head>
<body>
{html_content}
</body>
</html>"""
    
    return full_html.encode('utf-8')


def convert_to_md(text: str) -> bytes:
    """Return text as Markdown format."""
    return text.encode('utf-8')


def get_download_data(text: str, format_type: str) -> tuple[bytes, str, str]:
    """Get download data for the specified format."""
    converters = {
        "txt": (convert_to_txt, "text/plain", "ocr_result.txt"),
        "pdf": (convert_to_pdf, "application/pdf", "ocr_result.pdf"),
        "docx": (convert_to_docx, "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "ocr_result.docx"),
        "html": (convert_to_html, "text/html", "ocr_result.html"),
        "md": (convert_to_md, "text/markdown", "ocr_result.md"),
    }
    
    converter, mime_type, filename = converters[format_type]
    data = converter(text)
    return data, mime_type, filename


def main():
    st.set_page_config(
        page_title="DeepSeek-OCR Document Processor",
        page_icon="📄",
        layout="wide"
    )
    
    st.title("📄 DeepSeek-OCR Document Processor")
    st.markdown("""
    Upload PDF documents to extract text using the DeepSeek-OCR model.
    Download results in multiple formats: TXT, PDF, DOCX, HTML, or Markdown.
    """)
    
    # Sidebar configuration
    with st.sidebar:
        st.header("⚙️ Configuration")
        
        ocr_mode = st.selectbox(
            "OCR Mode",
            options=["markdown", "free_ocr", "ocr"],
            format_func=lambda x: {
                "markdown": "Convert to Markdown",
                "free_ocr": "Free OCR",
                "ocr": "Basic OCR"
            }[x]
        )
        
        st.divider()
        
        st.header("📊 System Info")
        cuda_available = torch.cuda.is_available()
        st.write(f"CUDA Available: {'✅' if cuda_available else '❌'}")
        if cuda_available:
            st.write(f"GPU: {torch.cuda.get_device_name(0)}")
            st.write(f"Memory: {torch.cuda.get_device_properties(0).total_memory / 1e9:.1f} GB")
    
    # File upload
    uploaded_file = st.file_uploader(
        "Upload PDF Document",
        type=["pdf"],
        help="Upload a PDF file containing text and/or images for OCR processing"
    )
    
    if uploaded_file is not None:
        st.info(f"📁 Uploaded: {uploaded_file.name} ({uploaded_file.size / 1024:.1f} KB)")
        
        # Process button
        if st.button("🚀 Process Document", type="primary"):
            with st.spinner("Loading model..."):
                model, tokenizer = load_model()
            
            if model is None or tokenizer is None:
                st.error("Failed to load model. Please check the logs.")
                return
            
            with st.spinner("Converting PDF to images..."):
                images = pdf_to_images(uploaded_file)
            
            st.success(f"Found {len(images)} page(s)")
            
            # Process each page
            all_results = []
            progress_bar = st.progress(0)
            
            for i, image in enumerate(images):
                with st.spinner(f"Processing page {i + 1}/{len(images)}..."):
                    result = process_image(model, tokenizer, image, ocr_mode)
                    all_results.append(f"## Page {i + 1}\n\n{result}")
                
                progress_bar.progress((i + 1) / len(images))
            
            # Combine results
            combined_result = "\n\n---\n\n".join(all_results)
            
            # Store in session state
            st.session_state['ocr_result'] = combined_result
            st.session_state['processed'] = True
    
    # Display results and download options
    if st.session_state.get('processed', False):
        st.divider()
        st.header("📝 OCR Results")
        
        result_text = st.session_state.get('ocr_result', '')
        
        # Display result
        with st.expander("View Full Text", expanded=True):
            st.markdown(result_text)
        
        # Download options
        st.subheader("📥 Download Options")
        
        col1, col2, col3, col4, col5 = st.columns(5)
        
        with col1:
            data, mime, filename = get_download_data(result_text, "txt")
            st.download_button(
                label="📄 TXT",
                data=data,
                file_name=filename,
                mime=mime
            )
        
        with col2:
            data, mime, filename = get_download_data(result_text, "pdf")
            st.download_button(
                label="📕 PDF",
                data=data,
                file_name=filename,
                mime=mime
            )
        
        with col3:
            data, mime, filename = get_download_data(result_text, "docx")
            st.download_button(
                label="📘 DOCX",
                data=data,
                file_name=filename,
                mime=mime
            )
        
        with col4:
            data, mime, filename = get_download_data(result_text, "html")
            st.download_button(
                label="🌐 HTML",
                data=data,
                file_name=filename,
                mime=mime
            )
        
        with col5:
            data, mime, filename = get_download_data(result_text, "md")
            st.download_button(
                label="📝 Markdown",
                data=data,
                file_name=filename,
                mime=mime
            )


if __name__ == "__main__":
    main()
