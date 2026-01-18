# app.py
import os
import traceback
from flask import Flask, request, jsonify
from werkzeug.utils import secure_filename
from flask_cors import CORS
from uvicorn import run as app_run

from rag import process_documents, create_rag_chain

app = Flask(__name__)
CORS(app, resources={r"/*": {"origins": "*"}})

UPLOAD_FOLDER = "uploads"
os.makedirs(UPLOAD_FOLDER, exist_ok=True)

app.config["UPLOAD_FOLDER"] = UPLOAD_FOLDER
app.config["MAX_CONTENT_LENGTH"] = 50 * 1024 * 1024  # 50 MB

vectorstore = None
rag_chain = None

@app.route("/")
def home():
    return {
        "status": "ok",
        "message": "GenAI Doc API is running"
    }


@app.route("/upload", methods=["POST", "OPTIONS"])
def upload_file():
    global vectorstore, rag_chain

    if request.method == "OPTIONS":
        return "", 200

    try:
        if "file" not in request.files:
            return jsonify({"error": "No file provided"}), 400

        file = request.files["file"]

        if file.filename == "":
            return jsonify({"error": "No file selected"}), 400

        filename = secure_filename(file.filename)
        filepath = os.path.join(app.config["UPLOAD_FOLDER"], filename)
        file.save(filepath)

        print(f"✅ File saved: {filepath}")
        print("🔍 Processing documents...")
        vectorstore = process_documents(filepath)
        print("✅ Vector store created")

        print("🧠 Creating RAG chain...")
        rag_chain = create_rag_chain(vectorstore)
        print("✅ RAG chain created!")

        return jsonify({
            "message": "Document uploaded and indexed successfully"
        }), 200

    except Exception as e:
        print("UPLOAD ERROR:")
        print(traceback.format_exc())
        return jsonify({"error": str(e)}), 500


@app.route("/chat", methods=["POST", "OPTIONS"])
def chat():
    global rag_chain

    if request.method == "OPTIONS":
        return "", 200

    if rag_chain is None:
        return jsonify({
            "error": "Please upload a document first",
            "details": "No vector store initialized yet."
        }), 400

    try:
        data = request.get_json(silent=True)
        if not data or "query" not in data:
            return jsonify({"error": "Query missing"}), 400

        print(f"💬 Query: {data['query']}")
        response = rag_chain.invoke(data["query"])
        print("✅ Response generated")
        return jsonify({"response": response}), 200

    except Exception as e:
        print("CHAT ERROR:")
        print(traceback.format_exc())
        return jsonify({
            "error": str(e),
            "details": "An unexpected error occurred while processing your query."
        }), 500


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)