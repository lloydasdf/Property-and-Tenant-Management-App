import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/attachment_service.dart';
import 'task_details_page.dart'; 

class TasksPage extends StatefulWidget {
  final bool showScaffold;
  const TasksPage({super.key, this.showScaffold = true});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  static const String _taskSortPrefKey = 'tasks_page_sort_option';
  final supabase = Supabase.instance.client;
  final AttachmentService attachmentService = AttachmentService();

  bool loading = true;
  List<Map<String, dynamic>> tasks = [];
  String _taskSortOption = 'Custom';

  final GlobalKey<_CompletedSectionState> _completedKey = GlobalKey<_CompletedSectionState>();

  @override
  void initState() {
    super.initState();
    _initializePage();
  }

  Future<void> _initializePage() async {
    await _loadSortPreference();
    await _loadTasks();
  }

  Future<void> _loadSortPreference() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_taskSortPrefKey);
    if (saved == null || saved.isEmpty) return;
    if (!mounted) return;
    setState(() => _taskSortOption = saved);
  }

  Future<void> _saveSortPreference(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_taskSortPrefKey, value);
  }

  Future<void> _loadTasks() async {
    setState(() => loading = true);
    try {
      final res = await supabase
          .from('tasks')
          .select('*, subtasks(*), attachments(*)')
          .eq('completed', false)
          .order('order_index', ascending: true)
          .order('created_at', ascending: true);

      tasks = List<Map<String, dynamic>>.from(res ?? []);
      _applySortToTasks();
    } catch (e) {
      debugPrint('loadTasks error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load tasks: $e')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _applySortToTasks() {
    if (_taskSortOption == 'Custom') return;
    tasks.sort((a, b) {
      switch (_taskSortOption) {
        case 'Due Date: Earliest First':
          final dA = DateTime.tryParse(a['due_date']?.toString() ?? '') ?? DateTime(2100);
          final dB = DateTime.tryParse(b['due_date']?.toString() ?? '') ?? DateTime(2100);
          return dA.compareTo(dB);
        case 'Due Date: Latest First':
          final dA = DateTime.tryParse(a['due_date']?.toString() ?? '') ?? DateTime(1900);
          final dB = DateTime.tryParse(b['due_date']?.toString() ?? '') ?? DateTime(1900);
          return dB.compareTo(dA);
        case 'Title: A-Z':
          return (a['title'] ?? '').toString().toLowerCase().compareTo((b['title'] ?? '').toString().toLowerCase());
        case 'Title: Z-A':
          return (b['title'] ?? '').toString().toLowerCase().compareTo((a['title'] ?? '').toString().toLowerCase());
        case 'Created: Newest First':
          final cA = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime(1900);
          final cB = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime(1900);
          return cB.compareTo(cA);
        case 'Created: Oldest First':
          final cA = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime(2100);
          final cB = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime(2100);
          return cA.compareTo(cB);
        default:
          return 0;
      }
    });
  }

  Future<void> _onSortChanged(String value) async {
    setState(() {
      _taskSortOption = value;
      _applySortToTasks();
    });
    await _saveSortPreference(value);
  }

  Future<void> _onReorderTasks(int oldIndex, int newIndex) async {
    setState(() {
      if (oldIndex < newIndex) newIndex -= 1;
      final item = tasks.removeAt(oldIndex);
      tasks.insert(newIndex, item);
      _taskSortOption = 'Custom';
    });

    await _saveSortPreference('Custom');

    try {
      for (int i = 0; i < tasks.length; i++) {
        final id = _idToString(tasks[i]['id']);
        if (id.isEmpty) continue;
        await supabase.from('tasks').update({'order_index': i}).eq('id', id);
      }
    } catch (e) {
      debugPrint('_onReorderTasks error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save task order: $e')),
        );
      }
    }
  }

  String _idToString(dynamic id) {
    if (id == null) return '';
    return id.toString();
  }

  Future<void> _setCompleted(dynamic id, bool value) async {
    final idValue = _idToString(id);
    if (idValue.isEmpty) return;

    try {
      await supabase
          .from('tasks')
          .update({'completed': value, 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', idValue);

      await _loadTasks();
      await _completedKey.currentState?.reload();
    } catch (e) {
      debugPrint('_setCompleted error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update task: $e')));
    }
  }

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: const Text('Delete task and its subtasks/attachments?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => loading = true);

    try {
      final idValue = _idToString(task['id']);
      final attachments = (task['attachments'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      for (final a in attachments) {
        final filePath = (a['file_path'] ?? '').toString();
        final aId = (a['id'] ?? '').toString();
        if (filePath.isNotEmpty) {
          try {
            await supabase.storage.from('task_attachments').remove([filePath]);
          } catch (e) {
            debugPrint('failed to remove storage file $filePath: $e');
          }
        }
        if (aId.isNotEmpty) {
          try {
            await supabase.from('attachments').delete().eq('id', aId);
          } catch (e) {
            debugPrint('failed to delete attachments row $aId: $e');
          }
        }
      }

      await supabase.from('subtasks').delete().eq('task_id', idValue);
      await supabase.from('tasks').delete().eq('id', idValue);

      await _loadTasks();
      await _completedKey.currentState?.reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task deleted')));
    } catch (e) {
      debugPrint('deleteTask error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _createQuickTask() async {
    try {
      final insert = await supabase.from('tasks').insert({
        'title': 'New task',
        'description': '',
        'completed': false,
        'order_index': 9999,
        'created_at': DateTime.now().toIso8601String(),
      }).select().single();

      final newId = insert['id'];
      final full = await supabase.from('tasks').select('*, subtasks(*), attachments(*)').eq('id', newId).maybeSingle();
      final taskMap = (full != null) ? Map<String, dynamic>.from(full as Map) : Map<String, dynamic>.from(insert as Map);

      final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailsPage(task: taskMap)));
      if (result != null) {
        await _loadTasks();
        await _completedKey.currentState?.reload();
      } else {
        await _loadTasks();
      }
    } catch (e) {
      debugPrint('_createQuickTask error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Create failed: $e')));
    }
  }

  Future<void> _openDetails(Map<String, dynamic> t) async {
    try {
      final idValue = _idToString(t['id']);
      final res = await supabase.from('tasks').select('*, subtasks(*), attachments(*)').eq('id', idValue).maybeSingle();
      final full = res != null ? Map<String, dynamic>.from(res as Map) : t;
      final changed = await Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailsPage(task: full)));
      if (changed != null) {
        await _loadTasks();
        await _completedKey.currentState?.reload();
      }
    } catch (e) {
      debugPrint('_openDetails error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        
        final content = loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadTasks,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      _buildSortHeader(isDesktop: isDesktop),
                      _buildActiveTasksList(isDesktop: isDesktop),
                      
                      const SizedBox(height: 16),
                      
                      // Completed Section
                      _CompletedSection(key: _completedKey, onRefreshParent: _loadTasks, isDesktop: isDesktop),
                      
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
              );

        if (widget.showScaffold) {
           return Scaffold(
            appBar: AppBar(
              title: const Text('Tasks'),
              elevation: 0,
              centerTitle: true,
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.sort),
                  initialValue: _taskSortOption,
                  onSelected: _onSortChanged,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'Custom', child: Text('Custom (Drag to reorder)')),
                    PopupMenuItem(value: 'Due Date: Earliest First', child: Text('Due Date: Earliest First')),
                    PopupMenuItem(value: 'Due Date: Latest First', child: Text('Due Date: Latest First')),
                    PopupMenuItem(value: 'Title: A-Z', child: Text('Title: A-Z')),
                    PopupMenuItem(value: 'Title: Z-A', child: Text('Title: Z-A')),
                    PopupMenuItem(value: 'Created: Newest First', child: Text('Created: Newest First')),
                    PopupMenuItem(value: 'Created: Oldest First', child: Text('Created: Oldest First')),
                  ],
                ),
              ],
            ),
            body: content,
            floatingActionButton: FloatingActionButton(
              onPressed: _createQuickTask,
              child: const Icon(Icons.add),
            ),
          );
        } else {
           // Embedded view
           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               Padding(
                 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                 child: Row(
                   mainAxisAlignment: MainAxisAlignment.spaceBetween,
                   children: [
                     Text("Task List", style: Theme.of(context).textTheme.titleMedium),
                     ElevatedButton.icon(
                        onPressed: _createQuickTask,
                        icon: const Icon(Icons.add),
                        label: const Text("New Task"),
                      )
                   ],
                 ),
               ),
               Expanded(child: content),
             ],
           );
        }
      }
    );
  }

  Widget _buildSortHeader({required bool isDesktop}) {
    if (widget.showScaffold) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 12),
      child: Row(
        children: [
          Text('Sort: $_taskSortOption', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const Spacer(),
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            initialValue: _taskSortOption,
            onSelected: _onSortChanged,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Custom', child: Text('Custom (Drag to reorder)')),
              PopupMenuItem(value: 'Due Date: Earliest First', child: Text('Due Date: Earliest First')),
              PopupMenuItem(value: 'Due Date: Latest First', child: Text('Due Date: Latest First')),
              PopupMenuItem(value: 'Title: A-Z', child: Text('Title: A-Z')),
              PopupMenuItem(value: 'Title: Z-A', child: Text('Title: Z-A')),
              PopupMenuItem(value: 'Created: Newest First', child: Text('Created: Newest First')),
              PopupMenuItem(value: 'Created: Oldest First', child: Text('Created: Oldest First')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTasksList({required bool isDesktop}) {
    if (tasks.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(20), child: Text("No active tasks")));

    return ReorderableListView.builder(
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tasks.length,
      onReorder: _onReorderTasks,
      itemBuilder: (context, index) {
        final t = tasks[index];
        final canDrag = true;
        return Container(
          key: ValueKey('task-${_idToString(t['id'])}'),
          child: _buildTaskCard(t, isDesktop: isDesktop, canDrag: canDrag, dragIndex: index),
        );
      },
    );
  }

  // Mobile Card Builder (Kept mostly same)
  Widget _buildTaskCard(Map<String, dynamic> t, {required bool isDesktop, required bool canDrag, required int dragIndex}) {
    final title = (t['title'] ?? '').toString();
    final desc = (t['description'] ?? '').toString();
    final due = _formatDate(t['due_date']);
    final subtasks = (t['subtasks'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final attachments = (t['attachments'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Card(
      margin: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 12, vertical: 8), 
      elevation: 1.5,
      shadowColor: Colors.black.withOpacity(0.08), 
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.1)), 
      ),
      color: Theme.of(context).cardColor, 
      child: InkWell( 
        onTap: () => _openDetails(t),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14), 
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () => _setCompleted(t['id'], !(t['completed'] == true)),
                child: Container(
                  width: 24, 
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (t['completed'] == true) ? Colors.green : Colors.transparent, 
                    border: Border.all(
                      color: (t['completed'] == true) ? Colors.green : Theme.of(context).dividerColor,
                      width: 2
                    ), 
                  ),
                  child: (t['completed'] == true)
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            title, 
                            style: TextStyle(
                              fontSize: 16, 
                              fontWeight: FontWeight.w600, 
                              decoration: (t['completed'] == true) ? TextDecoration.lineThrough : null,
                              color: (t['completed'] == true) ? Theme.of(context).disabledColor : null,
                            ) 
                          ),
                        ),
                        if (due.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(left: 8.0),
                            child: Text(
                              due, 
                              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12, fontWeight: FontWeight.w500) 
                            ),
                          ),
                      ],
                    ),

                    if (desc.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        desc, 
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)) 
                      ),
                    ],

                    if (subtasks.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: subtasks.where((s) => s['is_done'] == true).length / subtasks.length,
                        backgroundColor: Theme.of(context).dividerColor.withOpacity(0.3),
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.green.shade300),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${subtasks.where((s) => s['is_done'] == true).length}/${subtasks.length} subtasks",
                        style: TextStyle(fontSize: 11, color: Theme.of(context).disabledColor),
                      )
                    ],

                    if (attachments.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.attach_file, size: 14, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            "${attachments.length} attachment${attachments.length > 1 ? 's' : ''}",
                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary),
                          ),
                        ],
                      )
                    ]
                  ],
                ),
              ),
              
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, size: 20, color: Theme.of(context).disabledColor),
                onSelected: (v) async {
                  if (v == 'delete') await _deleteTask(t);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
              if (canDrag)
                ReorderableDragStartListener(
                  index: dragIndex,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.drag_indicator_rounded, size: 20, color: Theme.of(context).disabledColor),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(dynamic v) {
    if (v == null) return '';
    try {
      final dt = DateTime.tryParse(v.toString());
      if (dt == null) return v.toString();
      return '${dt.month}/${dt.day}'; 
    } catch (_) {
      return v.toString();
    }
  }
}

class _CompletedSection extends StatefulWidget {
  final Future<void> Function() onRefreshParent;
  final bool isDesktop;
  const _CompletedSection({super.key, required this.onRefreshParent, this.isDesktop = false});

  @override
  State<_CompletedSection> createState() => _CompletedSectionState();
}

class _CompletedSectionState extends State<_CompletedSection> {
  final supabase = Supabase.instance.client;
  bool expanded = false;

  @override
  void initState() {
    super.initState();
    _loadCompleted();
  }
  bool loading = false;
  List<Map<String, dynamic>> completed = [];

  Future<void> reload() async => _loadCompleted();

  Future<void> showAndReload() async {
    await _loadCompleted();
    if (mounted) setState(() => expanded = true);
  }

  Future<void> _loadCompleted() async {
    setState(() => loading = true);
    try {
      final res = await supabase.from('tasks').select('id, title, description, updated_at').eq('completed', true).order('updated_at', ascending: false);
      completed = List<Map<String, dynamic>>.from(res ?? []);
    } catch (e) {
      debugPrint('_loadCompleted error: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _markUndone(String id) async {
    try {
      await supabase.from('tasks').update({'completed': false}).eq('id', id);
      await _loadCompleted();
      widget.onRefreshParent();
    } catch (e) {
      debugPrint('_markUndone error: $e');
    }
  }

  Future<void> _deleteCompletedTask(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Task?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    
    if (confirm != true) return;

    try {
      await supabase.from('subtasks').delete().eq('task_id', id);
      await supabase.from('tasks').delete().eq('id', id);
      await _loadCompleted();
    } catch (e) {
      debugPrint('_deleteCompletedTask error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: () async {
            setState(() => expanded = !expanded);
            if (expanded) await _loadCompleted();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Text('Completed', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 12, 
                  backgroundColor: Theme.of(context).colorScheme.surfaceVariant, 
                  child: Text('${completed.length}', style: const TextStyle(fontSize: 12))
                ),
                const Spacer(),
                Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
              ],
            ),
          ),
        ),
        if (expanded)
          loading
              ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())
              : widget.isDesktop
                  ? _buildDesktopTable()
                  : Column(
                      children: completed.map((t) => _buildMobileTile(t)).toList(),
                    ),
      ],
    );
  }

  Widget _buildMobileTile(Map<String, dynamic> t) {
    return ListTile(
      leading: IconButton(
        icon: const Icon(Icons.check_circle, color: Colors.green),
        tooltip: "Mark as Incomplete",
        onPressed: () => _markUndone(t['id'].toString()),
      ),
      title: Text(
        t['title'] ?? '',
        style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey),
      ),
      subtitle: (t['description'] ?? '').toString().isNotEmpty 
          ? Text(t['description'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis) 
          : null,
      trailing: IconButton(
        icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
        onPressed: () => _deleteCompletedTask(t['id'].toString()),
      ),
      onTap: () async {
         // Details
      },
    );
  }

  Widget _buildDesktopTable() {
     if (completed.isEmpty) return const SizedBox();
     
     return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outline.withOpacity(0.2)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: DataTable(
          headingRowColor: MaterialStateProperty.all(Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3)),
          columns: const [
            DataColumn(label: Text("Reopen")),
            DataColumn(label: Text("Task")),
            DataColumn(label: Text("Actions")),
          ],
          rows: completed.map((t) {
            return DataRow(cells: [
               DataCell(
                 IconButton(
                   icon: const Icon(Icons.restore),
                   tooltip: "Mark as Incomplete",
                   onPressed: () => _markUndone(t['id'].toString()),
                 )
               ),
               DataCell(
                 Text(t['title'] ?? '', style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey))
               ),
               DataCell(
                 IconButton(
                    icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                    onPressed: () => _deleteCompletedTask(t['id'].toString()),
                  )
               )
            ]);
          }).toList(),
        ),
      ),
    );
  }
}
