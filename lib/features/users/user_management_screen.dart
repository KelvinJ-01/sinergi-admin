import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/admin_user.dart';
import '../../core/services/admin_user_service.dart';
import '../../core/theme/brand.dart';
import '../../shared/admin_shell.dart';
import 'user_name_dialog.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  late final AdminUserService _service;
  final _searchController = TextEditingController();
  List<AdminUser> _users = const [];
  bool _loading = true;
  bool _truncated = false;
  String? _error;
  String _filter = 'Semua status';
  String? _busyUserId;

  static const _filters = [
    'Semua status',
    'Aktif',
    'Belum verifikasi',
    'Ditangguhkan',
  ];

  @override
  void initState() {
    super.initState();
    _service = AdminUserService(Supabase.instance.client);
    _loadUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.fetchUsers();
      result.users.sort((a, b) {
        final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });
      if (!mounted) return;
      setState(() {
        _users = result.users;
        _truncated = result.truncated;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _loading = false;
      });
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString();
    if (message.contains('401') || message.contains('403')) {
      return 'Sesi tidak valid atau akun tidak memiliki izin administrator.';
    }
    if (message.contains('404')) {
      return 'Edge Function admin-users belum aktif. Deploy fungsi Supabase terlebih dahulu.';
    }
    return message.replaceFirst('Exception: ', '');
  }

  List<AdminUser> get _visibleUsers {
    final query = _searchController.text.trim().toLowerCase();
    return _users
        .where((user) {
          final matchesSearch =
              query.isEmpty ||
              user.displayName.toLowerCase().contains(query) ||
              user.email.toLowerCase().contains(query) ||
              user.phone.toLowerCase().contains(query) ||
              user.id.toLowerCase().contains(query);
          final matchesFilter = switch (_filter) {
            'Aktif' => !user.isSuspended && user.isVerified,
            'Belum verifikasi' => !user.isSuspended && !user.isVerified,
            'Ditangguhkan' => user.isSuspended,
            _ => true,
          };
          return matchesSearch && matchesFilter;
        })
        .toList(growable: false);
  }

  int get _activeCount =>
      _users.where((user) => !user.isSuspended && user.isVerified).length;
  int get _pendingCount =>
      _users.where((user) => !user.isSuspended && !user.isVerified).length;
  int get _suspendedCount => _users.where((user) => user.isSuspended).length;

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 32,
              28,
              compact ? 16 : 32,
              36,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeading(context),
                    const SizedBox(height: 24),
                    _buildStats(context, compact),
                    const SizedBox(height: 24),
                    _buildUserPanel(context, compact),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeading(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Manajemen Pengguna',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: SinergiBrand.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Pantau akun dan status akses pengguna aplikasi Sinergi.',
                style: TextStyle(color: SinergiBrand.muted, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: 'Muat ulang data',
          child: IconButton.filledTonal(
            onPressed: _loading ? null : _loadUsers,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
      ],
    );
  }

  Widget _buildStats(BuildContext context, bool compact) {
    final width = compact ? 160.0 : 220.0;
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        _StatCard(
          width: width,
          label: 'Total pengguna',
          value: _users.length,
          icon: Icons.people_alt_outlined,
          color: SinergiBrand.primary,
        ),
        _StatCard(
          width: width,
          label: 'Aktif',
          value: _activeCount,
          icon: Icons.check_circle_outline_rounded,
          color: SinergiBrand.success,
        ),
        _StatCard(
          width: width,
          label: 'Belum verifikasi',
          value: _pendingCount,
          icon: Icons.mark_email_unread_outlined,
          color: SinergiBrand.warning,
        ),
        _StatCard(
          width: width,
          label: 'Ditangguhkan',
          value: _suspendedCount,
          icon: Icons.block_outlined,
          color: SinergiBrand.danger,
        ),
      ],
    );
  }

  Widget _buildUserPanel(BuildContext context, bool compact) {
    final visibleUsers = _visibleUsers;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SinergiBrand.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(compact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Daftar pengguna',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${visibleUsers.length} dari ${_users.length} akun',
                            style: const TextStyle(
                              color: SinergiBrand.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!compact)
                      TextButton.icon(
                        onPressed: _loading ? null : _loadUsers,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Sinkronkan'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                if (compact) ...[
                  _searchField(),
                  const SizedBox(height: 10),
                  _filterField(),
                ] else
                  Row(
                    children: [
                      Expanded(child: _searchField()),
                      const SizedBox(width: 12),
                      SizedBox(width: 220, child: _filterField()),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_truncated)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 17,
                    color: SinergiBrand.warning,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Daftar dibatasi hingga 10.000 akun. Hubungi pengembang untuk menambahkan pagination server-side.',
                      style: TextStyle(
                        color: SinergiBrand.warning,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _buildTableContent(context, visibleUsers, compact),
        ],
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(
        hintText: 'Cari nama, email, nomor, atau ID...',
        prefixIcon: Icon(Icons.search_rounded),
        isDense: true,
      ),
    );
  }

  Widget _filterField() {
    return DropdownButtonFormField<String>(
      key: ValueKey(_filter),
      initialValue: _filter,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Filter status',
        isDense: true,
      ),
      items: _filters
          .map((value) => DropdownMenuItem(value: value, child: Text(value)))
          .toList(growable: false),
      onChanged: (value) => setState(() => _filter = value ?? _filters.first),
    );
  }

  Widget _buildTableContent(
    BuildContext context,
    List<AdminUser> users,
    bool compact,
  ) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(56),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: SinergiBrand.danger,
            ),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loadUsers,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }
    if (users.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(44),
        child: Column(
          children: [
            const Icon(
              Icons.person_search_outlined,
              size: 42,
              color: SinergiBrand.muted,
            ),
            const SizedBox(height: 12),
            Text(
              _users.isEmpty
                  ? 'Belum ada pengguna.'
                  : 'Pengguna tidak ditemukan.',
              style: const TextStyle(color: SinergiBrand.muted),
            ),
          ],
        ),
      );
    }

    if (compact) {
      return Column(
        children: [
          for (final user in users) ...[
            _UserCard(
              user: user,
              busy: _busyUserId == user.id,
              onAction: (action) => _handleAction(user, action),
            ),
            const Divider(height: 1),
          ],
        ],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 54,
        dataRowMinHeight: 72,
        dataRowMaxHeight: 82,
        horizontalMargin: 22,
        columnSpacing: 30,
        columns: const [
          DataColumn(label: Text('PENGGUNA')),
          DataColumn(label: Text('EMAIL')),
          DataColumn(label: Text('TERDAFTAR')),
          DataColumn(label: Text('LOGIN TERAKHIR')),
          DataColumn(label: Text('STATUS')),
          DataColumn(label: Text('AKSI')),
        ],
        rows: [
          for (final user in users)
            DataRow(
              cells: [
                DataCell(_UserIdentity(user: user)),
                DataCell(
                  SizedBox(
                    width: 210,
                    child: Text(
                      user.email.isEmpty ? '-' : user.email,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(Text(_formatDate(user.createdAt))),
                DataCell(
                  Text(_formatDate(user.lastSignInAt, includeTime: true)),
                ),
                DataCell(_StatusBadge(user: user)),
                DataCell(
                  _UserActions(
                    user: user,
                    busy: _busyUserId == user.id,
                    onAction: (action) => _handleAction(user, action),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _handleAction(AdminUser user, String action) async {
    switch (action) {
      case 'details':
        await _showDetails(user);
        break;
      case 'edit':
        await _editName(user);
        break;
      case 'suspend':
        await _changeStatus(user, true);
        break;
      case 'activate':
        await _changeStatus(user, false);
        break;
    }
  }

  Future<void> _showDetails(AdminUser user) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Detail pengguna'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailLine(label: 'Nama', value: user.displayName),
              _DetailLine(label: 'Email', value: user.email),
              _DetailLine(
                label: 'Nomor telepon',
                value: user.phone.isEmpty ? '-' : user.phone,
              ),
              _DetailLine(label: 'User ID', value: user.id),
              _DetailLine(
                label: 'Tanggal daftar',
                value: _formatDate(user.createdAt, includeTime: true),
              ),
              _DetailLine(
                label: 'Login terakhir',
                value: _formatDate(user.lastSignInAt, includeTime: true),
              ),
              _DetailLine(
                label: 'Email terverifikasi',
                value: user.isVerified ? 'Ya' : 'Belum',
              ),
              _DetailLine(label: 'Status akun', value: user.statusLabel),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _editName(AdminUser user) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => UserNameDialog(initialName: user.name),
    );
    if (!mounted || name == null || name == user.name.trim()) return;

    await _runUserAction(
      user,
      () => _service.updateName(userId: user.id, name: name),
      'Nama pengguna diperbarui.',
    );
  }

  Future<void> _changeStatus(AdminUser user, bool suspend) async {
    final isSelf = user.id == Supabase.instance.client.auth.currentUser?.id;
    if (isSelf && suspend) {
      _showMessage(
        'Akun administrator yang sedang digunakan tidak dapat ditangguhkan.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(suspend ? 'Tangguhkan akun?' : 'Aktifkan kembali akun?'),
        content: Text(
          suspend
              ? 'Pengguna ${user.displayName} tidak dapat masuk ke aplikasi Sinergi selama akun ditangguhkan.'
              : 'Pengguna ${user.displayName} akan dapat masuk kembali ke aplikasi Sinergi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: suspend
                ? FilledButton.styleFrom(backgroundColor: SinergiBrand.danger)
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(suspend ? 'Tangguhkan' : 'Aktifkan'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    await _runUserAction(
      user,
      () => _service.setSuspended(userId: user.id, suspended: suspend),
      suspend
          ? 'Akun berhasil ditangguhkan.'
          : 'Akun berhasil diaktifkan kembali.',
    );
  }

  Future<void> _runUserAction(
    AdminUser user,
    Future<void> Function() operation,
    String successMessage,
  ) async {
    setState(() => _busyUserId = user.id);
    try {
      await operation();
      if (!mounted) return;
      _showMessage(successMessage);
      await _loadUsers();
    } on Object catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyError(error), isError: true);
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? SinergiBrand.danger : SinergiBrand.primary,
        ),
      );
  }

  static String _formatDate(DateTime? date, {bool includeTime = false}) {
    if (date == null) return '-';
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    final dateText = '${two(local.day)}/${two(local.month)}/${local.year}';
    if (!includeTime) return dateText;
    return '$dateText ${two(local.hour)}:${two(local.minute)}';
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SinergiBrand.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.toString(),
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SinergiBrand.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserIdentity extends StatelessWidget {
  const _UserIdentity({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: Row(
        children: [
          _Avatar(name: user.displayName),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              user.displayName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.busy,
    required this.onAction,
  });

  final AdminUser user;
  final bool busy;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Avatar(name: user.displayName, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  user.email.isEmpty ? '-' : user.email,
                  style: const TextStyle(
                    color: SinergiBrand.muted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 9),
                _StatusBadge(user: user),
              ],
            ),
          ),
          _UserActions(user: user, busy: busy, onAction: onAction),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.size = 38});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return CircleAvatar(
      radius: size / 2,
      backgroundColor: SinergiBrand.primaryLight,
      child: Text(
        initials.isEmpty ? 'S' : initials,
        style: const TextStyle(
          color: SinergiBrand.primary,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final color = user.isSuspended
        ? SinergiBrand.danger
        : user.isVerified
        ? SinergiBrand.success
        : SinergiBrand.warning;
    final background = color.withValues(alpha: 0.1);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        user.statusLabel,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _UserActions extends StatelessWidget {
  const _UserActions({
    required this.user,
    required this.busy,
    required this.onAction,
  });

  final AdminUser user;
  final bool busy;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox.square(
        dimension: 36,
        child: Padding(
          padding: EdgeInsets.all(9),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Aksi pengguna',
      onSelected: onAction,
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'details',
          child: ListTile(
            leading: Icon(Icons.visibility_outlined),
            title: Text('Lihat detail'),
            dense: true,
          ),
        ),
        const PopupMenuItem(
          value: 'edit',
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Ubah nama'),
            dense: true,
          ),
        ),
        PopupMenuItem(
          value: user.isSuspended ? 'activate' : 'suspend',
          child: ListTile(
            leading: Icon(
              user.isSuspended
                  ? Icons.check_circle_outline
                  : Icons.block_outlined,
              color: user.isSuspended
                  ? SinergiBrand.success
                  : SinergiBrand.danger,
            ),
            title: Text(
              user.isSuspended ? 'Aktifkan kembali' : 'Tangguhkan akun',
            ),
            dense: true,
          ),
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.more_horiz_rounded, color: SinergiBrand.muted),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: SinergiBrand.muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(value, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}
