import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

// Only import dart:html if on web
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ChatScreen(),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<Map<String, String>> messages = [];
  bool documentUploaded = false;
  final ScrollController _scrollController = ScrollController();

  // ✅ Use your LAN IP from Flask logs
  static const String baseUrl = "http://192.168.31.220:5000";

  Future<void> uploadFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'txt'],
    );

    if (result == null) return;

    final file = result.files.single;

    try {
      if (kIsWeb) {
        // 🌐 WEB: Use FormData
        if (file.bytes == null) {
          _showError("File data not available.");
          return;
        }

        final blob = html.Blob([file.bytes!], 'application/octet-stream');
        final formData = html.FormData();
        formData.appendBlob('file', blob, file.name);

        final request = html.HttpRequest();
        request.open('POST', '$baseUrl/upload');
        request.setRequestHeader('Accept', 'application/json');

        request.onLoad.listen((_) {
          if (request.status == 200) {
            _onUploadSuccess();
          } else {
            _showError('Upload failed: ${request.status} ${request.statusText}');
          }
        });

        request.onError.listen((_) {
          _showError('Network error during upload.');
        });

        request.send(formData);
      } else {
        // 📱 MOBILE/DESKTOP
        if (file.path == null) {
          _showError("File path not available.");
          return;
        }

        var request = http.MultipartRequest("POST", Uri.parse("$baseUrl/upload"));
        request.files.add(
          await http.MultipartFile.fromPath("file", file.path!, filename: file.name),
        );

        final response = await request.send();

        if (response.statusCode == 200) {
          await response.stream.bytesToString();
          _onUploadSuccess();
        } else {
          final errorBody = await response.stream.bytesToString();
          _showError('Upload failed: $errorBody');
        }
      }
    } catch (e, stack) {
      print("Upload error: $e\n$stack");
      _showError('Upload error: $e');
    }
  }

  void _onUploadSuccess() {
    setState(() {
      documentUploaded = true;
      messages.add({
        "role": "system",
        "content": "✅ Document uploaded and ready for Q&A!"
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Upload successful!')),
    );
  }

  Future<void> sendMessage() async {
    final userMessage = _controller.text.trim();
    if (userMessage.isEmpty) return;

    _addMessage("user", userMessage);
    _controller.clear();

    try {
      final response = await http.post(
        Uri.parse("$baseUrl/chat"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"query": userMessage}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final botReply = data["response"] ?? "No response.";
        _addMessage("bot", botReply);
      } else {
        final data = jsonDecode(response.body);
        final errorMsg = data["error"] ?? "Unknown error";
        _addMessage("bot", "❌ Error: $errorMsg");
      }
    } catch (e, stack) {
      print("Chat error: $e\n$stack");
      _addMessage("bot", "❌ Network error: $e");
    }
  }

  void _addMessage(String role, String content) {
    setState(() {
      messages.add({"role": role, "content": content});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("RAG Document Q&A"),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file),
            onPressed: uploadFile,
          ),
        ],
      ),
      body: Column(
        children: [
          if (!documentUploaded)
            Container(
              padding: const EdgeInsets.all(12),
              color: Colors.yellow[100],
              child: const Text(
                "⚠️ Please upload a PDF or TXT file first!",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                final isUser = msg["role"] == "user";
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUser ? Colors.blue[100] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      msg["content"]!,
                      style: TextStyle(
                        fontSize: 16,
                        color: isUser ? Colors.blue[900] : Colors.black87,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: "Ask a question about the document...",
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => sendMessage(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: sendMessage,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}