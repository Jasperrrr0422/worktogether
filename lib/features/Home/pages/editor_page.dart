import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Text;
import 'package:flutter_quill_extensions/flutter_quill_extensions.dart';

class EditorPage extends StatefulWidget {
  final String documentId;
  const EditorPage({super.key, required this.documentId});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  final _supabase = Supabase.instance.client;

  late QuillController _controller;
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _editorKey = GlobalKey();

  StreamSubscription? _subscription;
  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _cursorTimer;
  bool _suppressLocal = false;
  bool _loading = true;
  String? _errorMessage;

  // Collaborator related
  List<Map<String, dynamic>> _collaboratorUsers = [];
  List<String> _collaboratorIds = [];
  bool _loadingCollaborators = true;
  
  // Online users and cursor tracking
  Set<String> _onlineUsers = {};
  Map<String, CursorInfo> _userCursors = {};

  bool _isOwner = false;
  String? _currentUserId;
  Color _myColor = Colors.blue;

  @override
  void initState() {
    super.initState();
    _currentUserId = _supabase.auth.currentUser?.id;
    _myColor = _generateColor(_currentUserId ?? '');
    _controller = QuillController.basic();
    _controller.addListener(_onChanged);

    _loadDocument();
    _subscribeToChanges();
    _fetchCollaborators();
    _setupRealtimePresence();
    
    // Start periodic cursor broadcast
    _startCursorBroadcast();
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    _subscription?.cancel();
    _channel?.unsubscribe();
    _debounce?.cancel();
    _cursorTimer?.cancel();
    super.dispose();
  }

  /// Generate user color
  Color _generateColor(String userId) {
    final hash = userId.hashCode;
    final colors = [
      const Color(0xFF2196F3), // Blue
      const Color(0xFF4CAF50), // Green
      const Color(0xFFFF9800), // Orange
      const Color(0xFF9C27B0), // Purple
      const Color(0xFF009688), // Teal
      const Color(0xFFE91E63), // Pink
      const Color(0xFFFF5722), // Deep Orange
      const Color(0xFF3F51B5), // Indigo
    ];
    return colors[hash.abs() % colors.length];
  }

  /// Setup realtime presence and cursor sync
void _setupRealtimePresence() {
  _channel = _supabase.channel('document:${widget.documentId}')
    ..onPresenceSync((payload) {
      final presenceState = _channel?.presenceState();
      _updateOnlineUsers(presenceState);
    })
    ..onPresenceJoin((payload) {
      final presenceState = _channel?.presenceState();
      _updateOnlineUsers(presenceState);
    })
    ..onPresenceLeave((payload) {
      final presenceState = _channel?.presenceState();
      _updateOnlineUsers(presenceState);
    })
    ..onBroadcast(
      event: 'cursor',
      callback: (payload) {
        _handleCursorUpdate(payload);
      },
    )
    ..onBroadcast(
      event: 'delta',
      callback: (payload) {
        _handleDeltaUpdate(payload);
      },
    )
    .subscribe((status, [error]) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        print("Subscribed to document: ${widget.documentId}");
        await _channel?.track({
          'user_id': _currentUserId,
          'online_at': DateTime.now().toIso8601String(),
        });
      } else {
        print("Failed to subscribe to document: ${widget.documentId}, Error: $error");
      }
    });
}

  /// Start periodic cursor position broadcast
  void _startCursorBroadcast() {
    _cursorTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _broadcastCursor();
    });
  }

  /// Update online users list
  void _updateOnlineUsers(List<dynamic>? presenceState) {
    if (presenceState == null) return;
    
    final onlineUserIds = <String>{};
    for (var presence in presenceState) {
      if (presence is Map) {
        final userId = presence['user_id'] as String?;
        if (userId != null && userId != _currentUserId) {
          onlineUserIds.add(userId);
        }
      }
    }

    setState(() {
      _onlineUsers = onlineUserIds;
      // Remove cursors of offline users
      _userCursors.removeWhere((key, value) => !onlineUserIds.contains(key));
    });
  }

  /// Broadcast cursor position
  void _broadcastCursor() {
    if (_suppressLocal || !_focusNode.hasFocus) return;
    
    final selection = _controller.selection;
    if (!selection.isValid) return;

    _channel?.sendBroadcastMessage(
      event: 'cursor',
      payload: {
        'user_id': _currentUserId,
        'position': selection.baseOffset,
        'email': _supabase.auth.currentUser?.email ?? 'Anonymous',
        'color': _myColor.value,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
    );
  }

  /// Handle cursor update from other users
  void _handleCursorUpdate(Map<String, dynamic> payload) {
    final userId = payload['user_id'] as String?;
    final position = payload['position'] as int?;
    final email = payload['email'] as String?;
    final colorValue = payload['color'] as int?;

    if (userId == null || userId == _currentUserId || position == null) return;

    setState(() {
      _userCursors[userId] = CursorInfo(
        position: position,
        color: colorValue != null ? Color(colorValue) : Colors.grey,
        email: email ?? 'User',
        lastUpdate: DateTime.now(),
      );
    });

    // Auto-remove inactive cursors after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          final cursor = _userCursors[userId];
          if (cursor != null && 
              DateTime.now().difference(cursor.lastUpdate).inSeconds > 4) {
            _userCursors.remove(userId);
          }
        });
      }
    });
  }

  /// Handle real-time delta updates
  void _handleDeltaUpdate(Map<String, dynamic> payload) {
    try {
      final userId = payload['user_id'] as String?;
      if (userId == _currentUserId) return;

      final deltaJson = payload['delta'];
      if (deltaJson == null) return;

      _suppressLocal = true;
      
      final newDoc = _parseDocument(deltaJson);
      _controller.document = newDoc;

      Future.delayed(const Duration(milliseconds: 50), () {
        _suppressLocal = false;
      });
    } catch (e) {
      print('Error applying delta: $e');
    }
  }

Future<void> _loadDocument() async {
  try {
    final doc = await _supabase
        .from('documents')
        .select('content, owner_id, collaborators')
        .eq('id', widget.documentId)
        .single();

    if (doc == null) {
      // 如果文件不存在或已被删除
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("This document no longer exists.")),
      );
      Navigator.of(context).pushReplacementNamed('/home');
      return;
    }

    final List<String> collaborators = List<String>.from(doc['collaborators'] ?? []);
    final ownerId = doc['owner_id'];

    if (ownerId != _supabase.auth.currentUser?.id && !collaborators.contains(_supabase.auth.currentUser?.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You do not have permission to view or edit this document")),
      );
      Navigator.pop(context);
      return;
    }

    final raw = doc['content'];
    final Document document = _parseDocument(raw);

    setState(() {
      _controller = QuillController(
        document: document,
        selection: const TextSelection.collapsed(offset: 0),
      )..addListener(_onChanged);

      _isOwner = ownerId == _supabase.auth.currentUser?.id;
      _collaboratorIds = collaborators;
      _loading = false;
    });
  } catch (e) {
    setState(() {
      _errorMessage = e.toString();
      _loading = false;
    });
    print("Error loading document: $e");
  }
}
  /// Subscribe to database changes
void _subscribeToChanges() {
_subscription = _supabase
      .from('documents')
      .stream(primaryKey: ['id'])
      .eq('id', widget.documentId)
      .listen((rows) {
    if (rows.isEmpty) {
      print("Document no longer exists or is empty.");
      return;
    }

    final collaborators = List<String>.from(rows.first['collaborators'] ?? []);
    print("Collaborators updated: $collaborators");

    // Check if the current user is either the owner or a collaborator
    final currentUserId = _supabase.auth.currentUser?.id;

    if (currentUserId != null && !collaborators.contains(currentUserId) && rows.first['owner_id'] != currentUserId) {
      // If the current user is neither the owner nor a collaborator
      print("User removed from document collaborators.");
      _handleRemovedFromDocument();
      return;
    }

    // Update collaborator list if it has changed
    if (!listEquals(collaborators, _collaboratorIds)) {
      print("Collaborators changed.");
      setState(() {
        _collaboratorIds = collaborators;
      });
      _fetchCollaborators();
    }
  });
}
  bool listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _handleRemovedFromDocument() {
  if (_isOwner) {
    // 不让拥有者退出
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("You cannot be removed from this document.")),
    );
    return;
  }

  if (mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("You have been removed from this document")),
    );
    Navigator.of(context).pop();  
  }
}

  Document _parseDocument(dynamic raw) {
    try {
      if (raw == null) {
        return Document()..insert(0, '\n');
      }
      final data = raw is String ? jsonDecode(raw) : raw;
      return Document.fromJson(data);
    } catch (_) {
      return Document()..insert(0, '\n');
    }
  }

  /// Handle document changes -> broadcast + save
  void _onChanged() {
    if (_suppressLocal) return;

    // Immediately broadcast delta changes
    final delta = _controller.document.toDelta();
    _channel?.sendBroadcastMessage(
      event: 'delta',
      payload: {
        'user_id': _currentUserId,
        'delta': delta.toJson(),
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
    );

    // Debounced save to database
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1000), () {
      final deltaJson = _controller.document.toDelta().toJson();
      _updateContent(deltaJson);
    });
  }

  Future<void> _updateContent(dynamic deltaJson) async {
  try {
    await _supabase.from('documents').update({
      'content': jsonEncode(deltaJson),
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', widget.documentId);
    print("Document content updated.");
  } catch (e) {
    print("Error updating document: $e");
    setState(() => _errorMessage = e.toString());
  }
}
  /// Fetch collaborators
  Future<void> _fetchCollaborators() async {
    if (_collaboratorIds.isEmpty) {
      setState(() {
        _collaboratorUsers = [];
        _loadingCollaborators = false;
      });
      return;
    }

    try {
      final users = await _supabase
          .from('profiles')
          .select('id, email')
          .inFilter('id', _collaboratorIds);

      setState(() {
        _collaboratorUsers = List<Map<String, dynamic>>.from(users);
        _loadingCollaborators = false;
      });
    } catch (e) {
      setState(() => _loadingCollaborators = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error loading collaborators: $e")),
        );
      }
    }
  }

  /// Invite collaborator
  Future<void> _inviteCollaborator(BuildContext context) async {
    final emailController = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Invite Collaborator"),
        content: TextField(
          controller: emailController,
          decoration: const InputDecoration(
            labelText: "Enter collaborator email",
            hintText: "email@example.com",
          ),
          keyboardType: TextInputType.emailAddress,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Please enter an email")),
                );
                return;
              }

              try {
                final users = await _supabase
                    .from('profiles')
                    .select('id')
                    .eq('email', email);

                if (users.isEmpty) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("User not found")),
                    );
                  }
                  return;
                }

                final userId = users.first['id'] as String;

                if (_collaboratorIds.contains(userId)) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("User is already a collaborator")),
                    );
                  }
                  return;
                }

                final updatedCollaborators = [..._collaboratorIds, userId];
                
                await _supabase.from('documents').update({
                  'collaborators': updatedCollaborators,
                }).eq('id', widget.documentId);

                setState(() {
                  _collaboratorIds = updatedCollaborators;
                });
                
                await _fetchCollaborators();

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Invitation sent to $email")),
                  );
                  Navigator.pop(context);
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Error: $e")),
                  );
                }
              }
            },
            child: const Text("Invite"),
          ),
        ],
      ),
    );
  }

  /// Remove collaborator
  Future<void> _removeCollaborator(String collaboratorId) async {
    try {
      final updatedCollaborators = _collaboratorIds
          .where((id) => id != collaboratorId)
          .toList();

      await _supabase
          .from('documents')
          .update({
            'collaborators': updatedCollaborators,
          })
          .eq('id', widget.documentId);

      setState(() {
        _collaboratorIds = updatedCollaborators;
      });
      
      await _fetchCollaborators();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Collaborator removed")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error removing collaborator: $e")),
        );
      }
    }
  }

  /// Calculate cursor position on screen
  Offset? _calculateCursorPosition(int textPosition) {
    try {
      final renderBox = _editorKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox == null) return null;

      // Simplified version: estimate position based on line height
      final lineHeight = 20.0;
      final leftPadding = 16.0;
      
      // Get text content to calculate line number
      final text = _controller.document.toPlainText();
      if (textPosition > text.length) return null;
      
      final textBeforeCursor = text.substring(0, textPosition);
      final lines = textBeforeCursor.split('\n');
      final lineNumber = lines.length - 1;
      final columnPosition = lines.last.length;
      
      final y = lineNumber * lineHeight + 8; // 8 is top padding
      final x = leftPadding + (columnPosition * 8); // 8 is estimated char width

      return Offset(x, y);
    } catch (e) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Document Editor"),
        actions: [
          if (_onlineUsers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Center(
                child: Chip(
                  avatar: const Icon(Icons.circle, color: Colors.green, size: 12),
                  label: Text('${_onlineUsers.length} online'),
                ),
              ),
            ),
          if (_isOwner)
            IconButton(
              icon: const Icon(Icons.person_add),
              onPressed: () => _inviteCollaborator(context),
              tooltip: "Invite Collaborator",
            ),
        ],
      ),
      body: Column(
        children: [
          if (_loadingCollaborators)
            const LinearProgressIndicator()
          else if (_collaboratorUsers.isNotEmpty)
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                itemCount: _collaboratorUsers.length,
                itemBuilder: (context, index) {
                  final user = _collaboratorUsers[index];
                  final email = user['email'] as String;
                  final id = user['id'] as String;
                  final isOnline = _onlineUsers.contains(id);
                  
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: Chip(
                      avatar: Icon(
                        Icons.circle,
                        color: isOnline ? Colors.green : Colors.grey,
                        size: 12,
                      ),
                      label: Text(email),
                      deleteIcon: _isOwner ? const Icon(Icons.close, size: 18) : null,
                      onDeleted: _isOwner 
                          ? () => _removeCollaborator(id)
                          : null,
                    ),
                  );
                },
              ),
            ),

          QuillSimpleToolbar(
            controller: _controller,
            config: QuillSimpleToolbarConfig(
              embedButtons: FlutterQuillEmbeds.toolbarButtons(),
              showAlignmentButtons: true,
              showBackgroundColorButton: true,
              showCenterAlignment: true,
              showColorButton: true,
              showDirection: true,
              showFontFamily: true,
              showFontSize: true,
              showHeaderStyle: true,
              showIndent: true,
              showLink: true,
              showSearchButton: false,
            ),
          ),

          Expanded(
            child: Stack(
              children: [
                // Editor
                Container(
                  key: _editorKey,
                  color: Colors.white,
                  child: QuillEditor(
                    controller: _controller,
                    focusNode: _focusNode,
                    scrollController: _scrollController,
                    config: QuillEditorConfig(
                      placeholder: "Start editing...",
                      padding: const EdgeInsets.all(16),
                      embedBuilders: FlutterQuillEmbeds.editorBuilders(),
                      expands: true,
                      autoFocus: false,
                      showCursor: true,
                    ),
                  ),
                ),

                // Collaborator cursor overlay
                ..._userCursors.entries.map((entry) {
                  final userId = entry.key;
                  final cursorInfo = entry.value;
                  final position = _calculateCursorPosition(cursorInfo.position);
                  
                  if (position == null) return const SizedBox.shrink();

                  return Positioned(
                    left: position.dx,
                    top: position.dy,
                    child: CollaboratorCursor(
                      color: cursorInfo.color,
                      email: cursorInfo.email,
                    ),
                  );
                }).toList(),
              ],
            ),
          ),

          if (_errorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8.0),
              color: Theme.of(context).colorScheme.errorContainer,
              child: Text(
                _errorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Cursor information class
class CursorInfo {
  final int position;
  final Color color;
  final String email;
  final DateTime lastUpdate;

  CursorInfo({
    required this.position,
    required this.color,
    required this.email,
    required this.lastUpdate,
  });
}

/// Collaborator cursor widget
class CollaboratorCursor extends StatelessWidget {
  final Color color;
  final String email;

  const CollaboratorCursor({
    super.key,
    required this.color,
    required this.email,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // User label
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            email.split('@').first, // Only show username part before @
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        // Cursor line
        Container(
          width: 2,
          height: 20,
          color: color,
        ),
      ],
    );
  }
}