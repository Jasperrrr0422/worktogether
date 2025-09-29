import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:rxdart/rxdart.dart';
import '../pages/editor_page.dart';
import '../../auth/pages/login_page.dart';

class HomePage extends StatefulWidget {
  final String username;
  final String email;

  const HomePage({super.key, required this.username, required this.email});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final supabase = Supabase.instance.client;

  // Rename the document
  Future<void> _renameDocument(BuildContext context, String docId, String currentTitle) async {
    final controller = TextEditingController(text: currentTitle);

    final newTitle = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Rename Document"),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: "Enter new title"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text("Save"),
          ),
        ],
      ),
    );

    if (newTitle != null && newTitle.isNotEmpty && newTitle != currentTitle) {
      try {
        await supabase
            .from('documents')
            .update({'title': newTitle})
            .eq('id', docId)
            .select();
        // Refresh data stream
        setState(() {});
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Failed to rename document: $e")),
          );
        }
      }
    }
  }

  // Invite a collaborator to the document
  Future<void> _inviteCollaborator(BuildContext context, String docId) async {
    final emailController = TextEditingController();

    final invitedEmail = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Invite Collaborator"),
        content: TextField(
          controller: emailController,
          decoration: const InputDecoration(hintText: "Enter collaborator email"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, emailController.text.trim()),
            child: const Text("Invite"),
          ),
        ],
      ),
    );

    if (invitedEmail == null || invitedEmail.isEmpty) return;

    try {
      final user = await supabase
          .from('profiles')
          .select('id')
          .eq('email', invitedEmail)
          .maybeSingle();

      if (user == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("User not found")),
          );
        }
        return;
      }

      final invitedUserId = user['id'].toString();

      final doc = await supabase
          .from('documents')
          .select('collaborators')
          .eq('id', docId)
          .maybeSingle();

      final currentRaw = (doc?['collaborators'] as List?) ?? [];
      final current = currentRaw.map((e) => e.toString()).toList();

      if (!current.contains(invitedUserId)) {
        current.add(invitedUserId);
        await supabase
            .from('documents')
            .update({'collaborators': current})
            .eq('id', docId)
            .select();
        setState(() {}); // Refresh data stream
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Invitation sent to $invitedEmail")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to invite collaborator: $e")),
        );
      }
    }
  }

  // Remove a collaborator (only owner can do this)
  Future<void> _removeCollaborator(BuildContext context, String docId, String collaboratorId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Remove Collaborator"),
        content: const Text("Are you sure you want to remove this collaborator? This action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Remove", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final doc = await supabase
          .from('documents')
          .select('collaborators')
          .eq('id', docId)
          .maybeSingle();

      if (doc == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Document not found")),
          );
        }
        return;
      }

      final currentRaw = (doc['collaborators'] as List?) ?? [];
      final currentCollaborators = currentRaw.map((e) => e.toString()).toList();

      if (currentCollaborators.contains(collaboratorId)) {
        currentCollaborators.remove(collaboratorId);
        await supabase
            .from('documents')
            .update({'collaborators': currentCollaborators})
            .eq('id', docId)
            .select();
        setState(() {}); // Refresh data stream
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Collaborator removed")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to remove collaborator: $e")),
        );
      }
    }
  }

  // Delete the document (only owner can do this)
  Future<void> _deleteDocument(BuildContext context, String docId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Document"),
        content: const Text("Are you sure you want to delete this document? This action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase
          .from('documents')
          .delete()
          .eq('id', docId)
          .select();
      setState(() {}); // Refresh data stream
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Document deleted")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to delete document: $e")),
        );
      }
    }
  }

  // Get documents for the user (either owner or collaborator)
  Stream<List<Map<String, dynamic>>> _userDocumentsStream() {
    final userId = supabase.auth.currentUser!.id.toString();

    final ownerStream = supabase
        .from('documents')
        .stream(primaryKey: ['id'])
        .eq('owner_id', userId);

    final allDocsStream = supabase.from('documents').stream(primaryKey: ['id']);

    final collabStream = allDocsStream.map((docs) {
      final filtered = docs.where((doc) {
        final collaboratorsRaw = (doc['collaborators'] as List?) ?? [];
        final collaborators =
            collaboratorsRaw.map((e) => e.toString()).toList();
        return collaborators.contains(userId);
      }).toList();
      return filtered;
    });

    return Rx.combineLatest2(
      ownerStream,
      collabStream,
      (List<Map<String, dynamic>> ownerDocs,
          List<Map<String, dynamic>> collabDocs) {
        final ownerWithRole =
            ownerDocs.map((d) => {...d, 'role': 'owner'}).toList();
        final collabWithRole =
            collabDocs.map((d) => {...d, 'role': 'collaborator'}).toList();
        return [...ownerWithRole, ...collabWithRole];
      },
    );
  }

  // Log out and navigate to login page
  Future<void> _logOut() async {
    await supabase.auth.signOut();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => LoginPage()), // Replace `LoginPage()` with the actual login screen widget
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = supabase.auth.currentUser!.id.toString();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Notes"),
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Center(child: Text(widget.username)),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logOut, // Log out button
            tooltip: "Log Out",
          ),
        ],
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _userDocumentsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(
                child: Text("No documents yet. Create or get invited!"));
          }

          final docs = snapshot.data!;

          return Scrollbar(
            thumbVisibility: true,
            child: ListView.builder(
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final doc = docs[index];
                final isOwner = doc['owner_id'] == userId;
                final role = isOwner ? 'owner' : 'collaborator';
                final collaborators = (doc['collaborators'] as List?) ?? [];

                return ListTile(
                  title: Text(doc['title'] ?? 'Untitled'),
                  subtitle: Text(
                    "Role: $role\nUpdated: ${doc['updated_at'] ?? doc['created_at'] ?? ''}",
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditorPage(documentId: doc['id']),
                      ),
                    );
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isOwner)
                        IconButton(
                          icon: const Icon(Icons.group_add),
                          onPressed: () =>
                              _inviteCollaborator(context, doc['id']),
                        ),
                      if (isOwner)
                        IconButton(
                          icon: const Icon(Icons.edit),
                          onPressed: () => _renameDocument(
                              context, doc['id'], doc['title'] ?? 'Untitled'),
                        ),
                      if (isOwner)
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteDocument(context, doc['id']),
                        ),
                      if (isOwner && collaborators.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline, color: Colors.blue),
                          onPressed: () => _removeCollaborator(context, doc['id'], collaborators[0]),
                        ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          try {
            await supabase.from('documents').insert({
              'title': 'Untitled Document',
              'content': [],
              'owner_id': userId,
              'collaborators': [],
            }).select(); // ✅ Insert also needs to select()
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("Failed to create document: $e")),
              );
            }
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}