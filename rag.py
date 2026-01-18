# rag.py
import os
from dotenv import load_dotenv

from langchain_community.document_loaders import PyPDFLoader, TextLoader
from langchain_text_splitters import RecursiveCharacterTextSplitter
from langchain_community.vectorstores import FAISS
from langchain_core.prompts import ChatPromptTemplate
from langchain_core.runnables import RunnablePassthrough
from langchain_core.output_parsers import StrOutputParser

from langchain_ollama import OllamaEmbeddings
from langchain_ollama import OllamaLLM

load_dotenv()

EMBEDDING_MODEL = "nomic-embed-text"
LLM_MODEL = "gemma3:1b"
OLLAMA_URL = "http://localhost:11434" ##this is working
# OLLAMA_URL = "http://host.docker.internal:11434"



def process_documents(file_path):
    if file_path.endswith(".pdf"):
        loader = PyPDFLoader(file_path)
    elif file_path.endswith(".txt"):
        loader = TextLoader(file_path)
    else:
        raise ValueError("Unsupported file type")

    docs = loader.load()

    text_splitter = RecursiveCharacterTextSplitter(
        chunk_size=500,
        chunk_overlap=50
    )

    splits = text_splitter.split_documents(docs)

    # ✅ CRITICAL: Filter out empty or whitespace-only chunks
    filtered_splits = [
        doc for doc in splits 
        if doc.page_content.strip()  # Only keep non-empty content
    ]

    print(f"📄 Total chunks: {len(splits)} → Non-empty: {len(filtered_splits)}")

    if not filtered_splits:
        raise ValueError("No valid text found in the document!")

    embeddings = OllamaEmbeddings(
        model=EMBEDDING_MODEL,
        base_url=OLLAMA_URL,
    )

    vectorstore = FAISS.from_documents(filtered_splits, embeddings)
    return vectorstore


def create_rag_chain(vectorstore):
    retriever = vectorstore.as_retriever(search_kwargs={"k": 4})

    prompt = ChatPromptTemplate.from_template(
        """You are an assistant for question-answering tasks.
Use the following retrieved context to answer the question.
If you don't know the answer, just say you don't know.

Context:
{context}

Question:
{question}

Answer:
"""
    )

    llm = OllamaLLM(
        model=LLM_MODEL,
        base_url=OLLAMA_URL,
        request_timeout=120,
    )

    rag_chain = (
        {
            "context": retriever | (lambda docs: "\n\n".join(d.page_content for d in docs)),
            "question": RunnablePassthrough(),
        }
        | prompt
        | llm
        | StrOutputParser()
    )

    return rag_chain