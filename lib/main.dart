import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_page.dart';
import 'services/auth_repository.dart';

const projectId = 'demo-course-lab11';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const useCloud = bool.fromEnvironment('FIREBASE_CLOUD');
  const options = useCloud
      ? FirebaseOptions(
          apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment(
            'FIREBASE_MESSAGING_SENDER_ID',
          ),
          projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
          authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
          storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
        )
      : FirebaseOptions(
          apiKey: 'demo-api-key',
          appId: '1:123456789:web:0123456789abcdef',
          messagingSenderId: '123456789',
          projectId: projectId,
          storageBucket: '$projectId.appspot.com',
        );
  await Firebase.initializeApp(options: options);
  final auth = FirebaseAuth.instance;
  final firestore = FirebaseFirestore.instance;
  final storage = FirebaseStorage.instance;
  if (!useCloud) {
    await auth.useAuthEmulator('127.0.0.1', 9099);
    firestore.useFirestoreEmulator('127.0.0.1', 8080);
    await storage.useStorageEmulator('127.0.0.1', 9199);
  }
  runApp(
    TaskApp(
      auth: AuthRepository(auth),
      collection: firestore.collection('tasks'),
      storage: storage,
      local: !useCloud,
    ),
  );
}

class TaskApp extends StatefulWidget {
  const TaskApp({
    super.key,
    required this.auth,
    required this.collection,
    required this.storage,
    required this.local,
  });

  final AuthRepository auth;
  final CollectionReference<Map<String, dynamic>> collection;
  final FirebaseStorage storage;
  final bool local;

  @override
  State<TaskApp> createState() => _TaskAppState();
}

class _TaskAppState extends State<TaskApp> {
  late final authChanges = widget.auth.authStateChanges();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Навчальні завдання',
      theme: ThemeData(colorSchemeSeed: const Color(0xff126564)),
      debugShowCheckedModeBanner: false,
      home: StreamBuilder<User?>(
        stream: authChanges,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return const Scaffold(body: Center(child: Text('Помилка входу')));
          }
          final user = snapshot.data;
          if (user == null) return AuthPage(repository: widget.auth);
          return TaskPage(
            key: ValueKey(user.uid),
            user: user,
            collection: widget.collection,
            storage: widget.storage,
            onSignOut: widget.auth.signOut,
            local: widget.local,
          );
        },
      ),
    );
  }
}

class TaskPage extends StatefulWidget {
  const TaskPage({
    super.key,
    required this.user,
    required this.collection,
    required this.storage,
    required this.onSignOut,
    required this.local,
  });

  final User user;
  final FirebaseStorage storage;
  final Future<void> Function() onSignOut;
  final bool local;

  final CollectionReference<Map<String, dynamic>> collection;

  @override
  State<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends State<TaskPage> {
  late final tasks = widget.collection
      .where('ownerId', isEqualTo: widget.user.uid)
      .snapshots();
  bool busy = false;

  double? progress;
  String? pendingStatus;

  Future<void> save(DocumentSnapshot<Map<String, dynamic>>? task) async {
    final draft = await showDialog<TaskDraft>(
      context: context,
      builder: (context) =>
          TaskDialog(title: task?.data()?['title'] as String?),
    );
    if (!mounted || draft == null) return;
    await write(() async {
      if (task != null) {
        await task.reference.update({'title': draft.title});
        return;
      }
      final document = widget.collection.doc();
      final data = <String, Object?>{
        'title': draft.title,
        'ownerId': widget.user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      };
      final image = draft.image;
      if (image == null) {
        await document.set(data);
        return;
      }
      final photo = widget.storage.ref(
        'task-images/${widget.user.uid}/${document.id}',
      );
      try {
        data['imageUrl'] = await upload(photo, image);
        data['imagePath'] = photo.fullPath;
        await document.set(data);
      } on FirebaseException {
        await removePhoto(photo);
        rethrow;
      }
    });
  }

  Future<void> remove(DocumentSnapshot<Map<String, dynamic>> task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Видалити завдання?'),
        content: Text(task.data()!['title'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Видалити'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await write(() async {
      final path = task.data()?['imagePath'] as String?;
      await task.reference.delete();
      if (path != null &&
          !await removePhoto(widget.storage.ref(path)) &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Запис видалено. Фото потребує окремого видалення.'),
          ),
        );
      }
    });
  }

  Future<String> upload(Reference photo, XFile image) async {
    final bytes = await image.readAsBytes();
    final mime = detectImageType(bytes);
    if (bytes.length > 5 * 1024 * 1024 || mime == null) {
      throw FirebaseException(plugin: 'storage', code: 'invalid-image');
    }
    if (mounted) {
      setState(() {
        pendingStatus = 'Завантаження фото';
        progress = 0;
      });
    }
    final upload = photo.putData(bytes, SettableMetadata(contentType: mime));
    final subscription = upload.snapshotEvents.listen((snapshot) {
      if (mounted && snapshot.totalBytes > 0) {
        setState(
          () => progress = snapshot.bytesTransferred / snapshot.totalBytes,
        );
      }
    }, onError: (Object _) {});
    try {
      await upload;
      if (mounted) setState(() => progress = 1);
      return await photo.getDownloadURL();
    } finally {
      await subscription.cancel();
    }
  }

  Future<bool> removePhoto(Reference photo) async {
    try {
      await photo.delete();
      return true;
    } on FirebaseException catch (error) {
      return error.code == 'object-not-found';
    }
  }

  Future<void> write(Future<void> Function() operation) async {
    setState(() => busy = true);
    try {
      await operation();
    } on FirebaseException catch (error) {
      if (mounted) {
        final message = switch (error.code) {
          'permission-denied' ||
          'unauthorized' => 'Дію заборонено правилами доступу.',
          'invalid-image' =>
            'Дозволено зображення PNG або JPEG розміром до 5 МБ.',
          _ => 'Не вдалося зберегти зміни.',
        };
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
          pendingStatus = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Навчальні завдання'),
        actions: [
          TextButton(
            onPressed: busy ? null : widget.onSignOut,
            child: const Text('Вийти'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Мої завдання',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(widget.user.email ?? ''),
                Text(
                  widget.local
                      ? 'Firebase Local Emulator Suite'
                      : 'Cloud Firestore',
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => save(null),
                    icon: const Icon(Icons.add),
                    label: const Text('Додати завдання'),
                  ),
                ),
                const SizedBox(height: 16),
                if (busy) ...[
                  if (pendingStatus != null)
                    Text('$pendingStatus… ${((progress ?? 0) * 100).round()}%'),
                  LinearProgressIndicator(value: progress),
                ],
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: tasks,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Помилка читання Firestore.'),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final documents = [...snapshot.data!.docs]
                        ..sort((first, second) {
                          final a = first.data()['createdAt'] as Timestamp?;
                          final b = second.data()['createdAt'] as Timestamp?;
                          return (a?.millisecondsSinceEpoch ?? 0).compareTo(
                            b?.millisecondsSinceEpoch ?? 0,
                          );
                        });
                      if (documents.isEmpty) {
                        return const Center(child: Text('Завдань поки немає'));
                      }
                      return ListView.builder(
                        itemCount: documents.length,
                        itemBuilder: (context, index) {
                          final task = documents[index];
                          return Card(
                            child: ListTile(
                              leading: switch (task.data()['imageUrl']) {
                                final String url => Image.network(
                                  url,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                                _ => const Icon(Icons.assignment_outlined),
                              },
                              title: Text(task.data()['title'] as String),
                              subtitle: task.data()['imageUrl'] != null
                                  ? const Text('Фото додано')
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: busy ? null : () => save(task),
                                    tooltip: 'Редагувати',
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    onPressed: busy ? null : () => remove(task),
                                    tooltip: 'Видалити',
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? detectImageType(List<int> bytes) {
  if (bytes.length < 8) return null;
  if (bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  const png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  for (var index = 0; index < png.length; index++) {
    if (bytes[index] != png[index]) return null;
  }
  return 'image/png';
}

class TaskDraft {
  const TaskDraft(this.title, this.image);

  final String title;
  final XFile? image;
}

class TaskDialog extends StatefulWidget {
  const TaskDialog({super.key, this.title});
  final String? title;

  @override
  State<TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<TaskDialog> {
  final form = GlobalKey<FormState>();
  late final controller = TextEditingController(text: widget.title);

  XFile? image;
  String? imageError;

  Future<void> selectImage() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final size = await file.length();
    if (!mounted) return;
    setState(() {
      image = size <= 5 * 1024 * 1024 ? file : null;
      imageError = image == null ? 'Файл має бути не більшим за 5 МБ.' : null;
    });
  }

  void submit() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, TaskDraft(controller.text.trim(), image));
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title == null ? 'Нове завдання' : 'Редагування завдання',
      ),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: controller,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Назва завдання'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Уведіть назву завдання'
                  : null,
              onFieldSubmitted: (_) => submit(),
            ),
            if (widget.title == null) ...[
              TextButton.icon(
                onPressed: selectImage,
                icon: const Icon(Icons.photo_outlined),
                label: const Text('Обрати фото'),
              ),
              if (image != null) Text(image!.name),
              if (imageError != null) Text(imageError!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Скасувати'),
        ),
        FilledButton(onPressed: submit, child: const Text('Зберегти')),
      ],
    );
  }
}
