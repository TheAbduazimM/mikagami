import 'package:material_ui/material_ui.dart';

import '../../../../data/services/auth_service.dart';
import '../../../../domain/models/note_folder.dart';
import '../view_models/notes_view_model.dart';

const List<String> folderPaletteHex = [
  '#4F46E5', // Индиго
  '#0EA5E9', // Голубой
  '#10B981', // Изумрудный
  '#F59E0B', // Янтарный
  '#EF4444', // Коралловый
  '#8B5CF6', // Фиолетовый
];

Color parseFolderColor(String hex) {
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean, radix: 16);
  if (value == null) return const Color(0xFF4F46E5);
  return Color(0xFF000000 | value);
}

/// Боковая панель папок и профиля аккаунта (как в «Заметках»).
class FoldersSidebar extends StatelessWidget {
  const FoldersSidebar({
    super.key,
    required this.folders,
    required this.selection,
    required this.totalNotesCount,
    required this.unfiledNotesCount,
    required this.noteCountForFolder,
    required this.currentUser,
    required this.onSelect,
    required this.onCreateFolder,
    required this.onEditFolder,
    required this.onDeleteFolder,
    required this.onOpenAccount,
  });

  final List<NoteFolder> folders;
  final FolderSelection selection;
  final int totalNotesCount;
  final int unfiledNotesCount;
  final int Function(String folderId) noteCountForFolder;
  final AppUser? currentUser;
  final ValueChanged<FolderSelection> onSelect;
  final VoidCallback onCreateFolder;
  final ValueChanged<NoteFolder> onEditFolder;
  final ValueChanged<NoteFolder> onDeleteFolder;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = currentUser;

    return Container(
      color: theme.colorScheme.surfaceContainerLowest,
      child: Column(
        children: [
          // Карточка аккаунта
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onOpenAccount,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: user != null
                          ? theme.colorScheme.primary
                          : theme.colorScheme.secondaryContainer,
                      foregroundColor: user != null
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSecondaryContainer,
                      child: user != null
                          ? Text(
                              user.initials,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : const Icon(Icons.person_outline_rounded, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user != null ? user.effectiveName : 'Локальный режим',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            user != null ? user.email : 'Войти в аккаунт',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),

          const Divider(height: 1),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                _FolderItemTile(
                  icon: Icons.folder_copy_rounded,
                  iconColor: theme.colorScheme.primary,
                  title: 'Все файлы',
                  count: totalNotesCount,
                  isSelected: selection.type == FolderFilterType.all,
                  onTap: () => onSelect(const FolderSelection.all()),
                ),
                _FolderItemTile(
                  icon: Icons.description_outlined,
                  iconColor: theme.colorScheme.onSurfaceVariant,
                  title: 'Без папки',
                  count: unfiledNotesCount,
                  isSelected: selection.type == FolderFilterType.unfiled,
                  onTap: () => onSelect(const FolderSelection.unfiled()),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'ПАПКИ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Новая папка',
                        visualDensity: VisualDensity.compact,
                        onPressed: onCreateFolder,
                        icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                if (folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Text(
                      'Создай папку, чтобы разложить заметки по темам.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final folder in folders)
                    _FolderItemTile(
                      icon: Icons.folder_rounded,
                      iconColor: parseFolderColor(folder.colorHex),
                      title: folder.name,
                      count: noteCountForFolder(folder.id),
                      isSelected:
                          selection.type == FolderFilterType.folder &&
                          selection.folderId == folder.id,
                      onTap: () => onSelect(FolderSelection.folder(folder.id)),
                      trailingMenu: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 16,
                        tooltip: 'Папка',
                        onSelected: (action) {
                          if (action == 'edit') onEditFolder(folder);
                          if (action == 'delete') onDeleteFolder(folder);
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, size: 17),
                                SizedBox(width: 8),
                                Text('Переименовать'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                  color: theme.colorScheme.error,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Удалить папку',
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),

          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onCreateFolder,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Новая папка'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderItemTile extends StatelessWidget {
  const _FolderItemTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.count,
    required this.isSelected,
    required this.onTap,
    this.trailingMenu,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? trailingMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: isSelected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.6)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            child: Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                ?trailingMenu,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
