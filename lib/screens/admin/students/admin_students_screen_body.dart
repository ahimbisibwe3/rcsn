// ignore_for_file: invalid_use_of_protected_member

part of 'admin_students_screen.dart';

extension _AdminStudentsBody on _AdminStudentsScreenState {
  List<Widget> _searchAndList() {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'Search name, student number or payment code',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Clear search',
                    onPressed: () => setState(_searchController.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Show archived'),
            selected: _showArchived,
            onSelected: (on) => setState(() => _showArchived = on),
          ),
        ),
      ),
      const Divider(height: 1),
      Expanded(child: _buildStudentList()),
    ];
  }
}
