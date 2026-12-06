class MenuPreparationTask {
  const MenuPreparationTask({
    required this.id,
    required this.label,
    this.assigneeId,
    this.done = false,
  });
  final String id, label;
  final String? assigneeId;
  final bool done;
  MenuPreparationTask copyWith({
    bool? done,
    String? assigneeId,
    bool unassign = false,
  }) => MenuPreparationTask(
    id: id,
    label: label,
    assigneeId: unassign ? null : assigneeId ?? this.assigneeId,
    done: done ?? this.done,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'assignee_id': assigneeId,
    'done': done,
  };
  factory MenuPreparationTask.fromJson(Map<String, dynamic> data) =>
      MenuPreparationTask(
        id: data['id'] as String,
        label: data['label'] as String,
        assigneeId: data['assignee_id'] as String?,
        done: data['done'] == true,
      );
}
