import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../categories.dart';
import '../services.dart';
import '../theme.dart';
import 'pin.dart';

// ---------------------------------------------------------------- model

class Expense {
  final String title, cat, sub;
  final int amount; // paise
  final int paidBy; // member index
  final List<int> shares; // paise owed per member index (0 = not part of it)
  final int ts;
  Expense(this.title, this.cat, this.sub, this.amount, this.paidBy, this.shares, this.ts);

  Map<String, dynamic> toMap() => {'title': title, 'cat': cat, 'sub': sub, 'amount': amount, 'paidBy': paidBy, 'shares': shares, 'ts': ts};
  factory Expense.fromMap(Map m) => Expense(m['title'] ?? '', m['cat'] ?? 'Other', m['sub'] ?? '', m['amount'] ?? 0, m['paidBy'] ?? 0,
      List<int>.from(m['shares'] ?? const []), m['ts'] ?? 0);
}

class Group {
  final String id, name;
  final List<String> members;
  final List<Expense> expenses;
  Group(this.id, this.name, this.members, this.expenses);

  factory Group.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Group(d.id, m['name'] ?? '', List<String>.from(m['members'] ?? const []),
        (m['expenses'] as List? ?? const []).map((e) => Expense.fromMap(e as Map)).toList());
  }

  int get total => expenses.fold(0, (a, e) => a + e.amount);

  /// Positive = is owed money, negative = owes money.
  List<int> get net {
    final n = List<int>.filled(members.length, 0);
    for (final e in expenses) {
      if (e.paidBy < n.length) n[e.paidBy] += e.amount;
      for (var i = 0; i < n.length && i < e.shares.length; i++) {
        n[i] -= e.shares[i];
      }
    }
    return n;
  }

  /// Fewest-transfers settlement: (from, to, paise).
  List<(int, int, int)> get settlements {
    final n = net;
    final cred = <int>[], debt = <int>[];
    for (var i = 0; i < n.length; i++) {
      if (n[i] > 0) cred.add(i);
      if (n[i] < 0) debt.add(i);
    }
    final out = <(int, int, int)>[];
    final c = [...n];
    while (cred.isNotEmpty && debt.isNotEmpty) {
      cred.sort((a, b) => c[b].compareTo(c[a]));
      debt.sort((a, b) => c[a].compareTo(c[b]));
      final cr = cred.first, de = debt.first;
      final amt = c[cr] < -c[de] ? c[cr] : -c[de];
      out.add((de, cr, amt));
      c[cr] -= amt;
      c[de] += amt;
      if (c[cr] == 0) cred.remove(cr);
      if (c[de] == 0) debt.remove(de);
    }
    return out;
  }
}

// ---------------------------------------------------------------- group list

class SplitterScreen extends StatelessWidget {
  final double? amount;
  final String? reason;
  const SplitterScreen({super.key, this.amount, this.reason});

  @override
  Widget build(BuildContext context) {
    final hasPrefill = amount != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Split money')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.group_add),
        label: const Text('New group'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewGroupScreen(prefillAmount: amount, prefillTitle: reason))),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: Db.groups.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
          if (!snap.hasData) return const PaylyLoader();
          final groups = snap.data!.docs.map(Group.from).toList();
          if (groups.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const IconBadge(Icons.groups, kPrimary, size: 72),
                  const SizedBox(height: 16),
                  const Text('Split a trip, dinner or any shared cost', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(hasPrefill ? 'Create a group to split this expense.' : 'Create a group, add every expense as it happens (auto, restaurant, tickets…), then settle up at the end.',
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                ]),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: groups.length,
            itemBuilder: (_, i) {
              final g = groups[i];
              final mine = g.net.isEmpty ? 0 : g.net[0];
              return FadeSlide(
                index: i,
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: const IconBadge(Icons.groups, kPrimary),
                    title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${g.members.length} people • ${g.expenses.length} expenses • ${rupees(g.total)}'),
                    trailing: g.expenses.isEmpty
                        ? null
                        : Text(mine == 0 ? 'Settled' : (mine > 0 ? 'You get\n${rupees(mine)}' : 'You owe\n${rupees(-mine)}'),
                            textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: mine >= 0 ? Colors.green : Colors.deepOrange)),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(id: g.id))),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- new group

class NewGroupScreen extends StatefulWidget {
  final double? prefillAmount;
  final String? prefillTitle;
  const NewGroupScreen({super.key, this.prefillAmount, this.prefillTitle});
  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  late final _name = TextEditingController(text: widget.prefillTitle ?? '');
  final List<TextEditingController> _members = [];

  @override
  void initState() {
    super.initState();
    _members.add(TextEditingController(text: Session.name.isEmpty ? 'You' : 'You (${Session.name})'));
    _members.add(TextEditingController());
  }

  Future<void> _create() async {
    final names = [for (final c in _members) c.text.trim()].where((n) => n.isNotEmpty).toList();
    if (_name.text.trim().isEmpty) return _toast('Give the group a name (e.g. Goa trip)');
    if (names.length < 2) return _toast('Add at least one more person');
    final ref = await Db.groups.add({'name': _name.text.trim(), 'members': names, 'expenses': [], 'ts': FieldValue.serverTimestamp()});
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => GroupScreen(id: ref.id, prefillAmount: widget.prefillAmount, prefillTitle: widget.prefillTitle)));
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Group name', hintText: 'Goa trip, Office lunch…', prefixIcon: Icon(Icons.groups))),
        const SizedBox(height: 16),
        const Text('People', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (var i = 0; i < _members.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _members[i],
              readOnly: i == 0,
              decoration: InputDecoration(
                labelText: i == 0 ? 'You' : 'Person ${i + 1}',
                prefixIcon: const Icon(Icons.person),
                suffixIcon: i > 1 ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _members.removeAt(i))) : null,
              ),
            ),
          ),
        TextButton.icon(onPressed: () => setState(() => _members.add(TextEditingController())), icon: const Icon(Icons.add), label: const Text('Add person')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _create, child: const Text('Create group')),
      ]),
    );
  }
}

// ---------------------------------------------------------------- group detail

class GroupScreen extends StatefulWidget {
  final String id;
  final double? prefillAmount;
  final String? prefillTitle;
  const GroupScreen({super.key, required this.id, this.prefillAmount, this.prefillTitle});
  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  bool _prefillDone = false;

  Future<void> _addExpense(Group g, {double? amount, String? title}) async {
    final e = await Navigator.push<Expense>(context, MaterialPageRoute(builder: (_) => AddExpenseScreen(group: g, amount: amount, title: title)));
    if (e == null) return;
    await Db.groups.doc(g.id).update({'expenses': FieldValue.arrayUnion([e.toMap()])});
  }

  Future<void> _deleteExpense(Group g, Expense e) async {
    await Db.groups.doc(g.id).update({'expenses': FieldValue.arrayRemove([e.toMap()])});
  }

  Future<void> _addMember(Group g) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add person'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Add'))],
      ),
    );
    if (name == null || name.isEmpty) return;
    await Db.groups.doc(g.id).update({'members': FieldValue.arrayUnion([name])});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.groups.doc(widget.id).snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return Scaffold(appBar: AppBar(), body: const PaylyLoader());
        if (!snap.data!.exists) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Group deleted')));
        final g = Group.from(snap.data!);
        if (!_prefillDone && widget.prefillAmount != null) {
          _prefillDone = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _addExpense(g, amount: widget.prefillAmount, title: widget.prefillTitle));
        }
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(g.name),
              actions: [
                IconButton(icon: const Icon(Icons.person_add_alt_1), tooltip: 'Add person', onPressed: () => _addMember(g)),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete group',
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete this group?'),
                        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
                      ),
                    );
                    if (ok == true) {
                      await Db.groups.doc(g.id).delete();
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
              ],
              bottom: const TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Colors.white,
                tabs: [Tab(text: 'Expenses'), Tab(text: 'Settle up'), Tab(text: 'Summary')],
              ),
            ),
            floatingActionButton: FloatingActionButton.extended(
              backgroundColor: kPrimary,
              foregroundColor: Colors.white,
              onPressed: () => _addExpense(g),
              icon: const Icon(Icons.add),
              label: const Text('Add expense'),
            ),
            body: TabBarView(children: [_expensesTab(g), _settleTab(g), _summaryTab(g)]),
          ),
        );
      },
    );
  }

  Widget _expensesTab(Group g) {
    if (g.expenses.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No expenses yet.\nAdd each one as it happens — auto, restaurant, tickets…', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey))));
    }
    final list = [...g.expenses]..sort((a, b) => b.ts.compareTo(a.ts));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      itemCount: list.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Card(
            color: kPrimary,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total spent', style: TextStyle(color: Colors.white70)),
                Text(rupees(g.total), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              ]),
            ),
          );
        }
        final e = list[i - 1];
        return FadeSlide(
          index: i - 1,
          child: Card(
            child: ListTile(
              leading: IconBadge(subIcon(e.sub, e.cat), catColor(e.cat)),
              title: Text(e.title.isEmpty ? (e.sub.isEmpty ? e.cat : e.sub) : e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${e.cat}${e.sub.isEmpty ? '' : ' • ${e.sub}'}\nPaid by ${g.members[e.paidBy.clamp(0, g.members.length - 1)]}'),
              isThreeLine: true,
              trailing: Text(rupees(e.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
              onLongPress: () => _deleteExpense(g, e),
            ),
          ),
        );
      },
    );
  }

  Widget _settleTab(Group g) {
    final net = g.net;
    final settle = g.settlements;
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Padding(padding: EdgeInsets.all(8), child: Text('Balances', style: TextStyle(fontWeight: FontWeight.bold))),
      for (var i = 0; i < g.members.length; i++)
        Card(
          child: ListTile(
            leading: CircleAvatar(backgroundColor: kPrimary.withValues(alpha: 0.12), child: Text(g.members[i].isEmpty ? '?' : g.members[i][0].toUpperCase(), style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold))),
            title: Text(g.members[i]),
            trailing: Text(net[i] == 0 ? 'Settled' : (net[i] > 0 ? 'gets ${rupees(net[i])}' : 'owes ${rupees(-net[i])}'),
                style: TextStyle(fontWeight: FontWeight.bold, color: net[i] >= 0 ? Colors.green : Colors.deepOrange)),
          ),
        ),
      const Padding(padding: EdgeInsets.fromLTRB(8, 16, 8, 8), child: Text('Who pays whom', style: TextStyle(fontWeight: FontWeight.bold))),
      if (settle.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('All settled 🎉', style: TextStyle(color: Colors.grey))),
      for (final s in settle)
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.swap_horiz, kAccent),
            title: Text('${g.members[s.$1]}  →  ${g.members[s.$2]}'),
            trailing: Text(rupees(s.$3), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
    ]);
  }

  Widget _summaryTab(Group g) {
    final byCat = <String, int>{};
    final bySub = <String, int>{};
    for (final e in g.expenses) {
      byCat[e.cat] = (byCat[e.cat] ?? 0) + e.amount;
      if (e.sub.isNotEmpty) bySub['${e.cat}|${e.sub}'] = (bySub['${e.cat}|${e.sub}'] ?? 0) + e.amount;
    }
    if (byCat.isEmpty) return const Center(child: Text('Nothing to summarise yet', style: TextStyle(color: Colors.grey)));
    final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final c in cats)
        Card(
          child: ExpansionTile(
            shape: const Border(),
            leading: IconBadge(kCategories[c.key]?.icon ?? Icons.label, catColor(c.key)),
            title: Text(c.key, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: LinearProgressIndicator(value: g.total == 0 ? 0 : c.value / g.total, color: catColor(c.key), backgroundColor: Colors.black12),
            trailing: Text(rupees(c.value), style: const TextStyle(fontWeight: FontWeight.bold)),
            children: [
              for (final s in bySub.entries.where((e) => e.key.startsWith('${c.key}|')))
                ListTile(dense: true, leading: Icon(subIcon(s.key.split('|')[1], c.key), size: 20), title: Text(s.key.split('|')[1]), trailing: Text(rupees(s.value))),
            ],
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- add expense

class AddExpenseScreen extends StatefulWidget {
  final Group group;
  final double? amount;
  final String? title;
  const AddExpenseScreen({super.key, required this.group, this.amount, this.title});
  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  late final _amount = TextEditingController(text: widget.amount?.toStringAsFixed(2) ?? '');
  late final _title = TextEditingController(text: widget.title ?? '');
  String _cat = 'Food';
  String _sub = '';
  int _paidBy = 0;
  bool _custom = false;
  late final List<bool> _in = List.filled(widget.group.members.length, true);
  late final List<TextEditingController> _vals = List.generate(widget.group.members.length, (_) => TextEditingController());
  Map<String, List<String>> _customSubs = {};

  @override
  void initState() {
    super.initState();
    Db.customSubs().then((m) {
      if (mounted) setState(() => _customSubs = m);
    });
  }

  int get _total => ((double.tryParse(_amount.text.trim()) ?? 0) * 100).round();

  (List<int>, String?) _shares() {
    final n = widget.group.members.length;
    final shares = List<int>.filled(n, 0);
    if (_total <= 0) return (shares, 'Enter the amount');
    final inc = [for (var i = 0; i < n; i++) if (_in[i]) i];
    if (inc.isEmpty) return (shares, 'Pick at least one person');
    if (!_custom) {
      final base = _total ~/ inc.length, rem = _total % inc.length;
      for (var k = 0; k < inc.length; k++) {
        shares[inc[k]] = base + (k < rem ? 1 : 0);
      }
      return (shares, null);
    }
    var sum = 0;
    for (final i in inc) {
      shares[i] = ((double.tryParse(_vals[i].text.trim()) ?? 0) * 100).round();
      sum += shares[i];
    }
    if (sum != _total) return (shares, sum < _total ? '${rupees(_total - sum)} not assigned yet' : '${rupees(sum - _total)} over the amount');
    return (shares, null);
  }

  Future<void> _addSub() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New $_cat item'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'e.g. Rapido')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Add'))],
      ),
    );
    if (name == null || name.isEmpty) return;
    await Db.addCustomSub(_cat, name);
    setState(() {
      _customSubs = {..._customSubs, _cat: [...?_customSubs[_cat], name]};
      _sub = name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final (shares, error) = _shares();
    final subs = [...kCategories[_cat]!.subs, ...?_customSubs[_cat]];
    return Scaffold(
      appBar: AppBar(title: const Text('Add expense')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _amount,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 26),
          decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Amount'),
        ),
        const SizedBox(height: 12),
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'What was it for? (optional)', prefixIcon: Icon(Icons.notes))),
        const SizedBox(height: 16),
        const Text('Category', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final e in kCategories.entries)
            ChoiceChip(
              avatar: Icon(e.value.icon, size: 18, color: _cat == e.key ? Colors.white : e.value.color),
              label: Text(e.key),
              selected: _cat == e.key,
              selectedColor: e.value.color,
              labelStyle: TextStyle(color: _cat == e.key ? Colors.white : null),
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _cat = e.key;
                _sub = '';
              }),
            ),
        ]),
        const SizedBox(height: 12),
        Text('Type of ${_cat.toLowerCase()}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final s in subs)
            ChoiceChip(
              avatar: Icon(subIcon(s, _cat), size: 18),
              label: Text(s),
              selected: _sub == s,
              onSelected: (v) => setState(() => _sub = v ? s : ''),
            ),
          ActionChip(avatar: const Icon(Icons.add, size: 18), label: const Text('Add new'), onPressed: _addSub),
        ]),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: _paidBy,
          decoration: const InputDecoration(labelText: 'Paid by', prefixIcon: Icon(Icons.account_balance_wallet)),
          items: [for (var i = 0; i < g.members.length; i++) DropdownMenuItem(value: i, child: Text(g.members[i]))],
          onChanged: (v) => setState(() => _paidBy = v ?? 0),
        ),
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(child: Text('Split between', style: TextStyle(fontWeight: FontWeight.bold))),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Equally')), ButtonSegment(value: true, label: Text('Custom'))],
            selected: {_custom},
            onSelectionChanged: (s) => setState(() => _custom = s.first),
          ),
        ]),
        const SizedBox(height: 4),
        Text(_custom ? 'Enter exactly what each ticked person owes.' : 'Untick anyone who was not part of this expense.', style: const TextStyle(fontSize: 12, color: Colors.grey)),
        for (var i = 0; i < g.members.length; i++)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(children: [
                Checkbox(value: _in[i], onChanged: (v) => setState(() => _in[i] = v ?? true)),
                Expanded(child: Text(g.members[i])),
                if (_custom && _in[i])
                  SizedBox(
                    width: 84,
                    child: TextField(controller: _vals[i], onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(prefixText: '₹', isDense: true)),
                  ),
                SizedBox(width: 80, child: Text(_in[i] ? rupees(shares[i]) : '—', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold))),
              ]),
            ),
          ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error, style: const TextStyle(color: Colors.deepOrange))),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.check),
          label: const Text('Add expense'),
          onPressed: error != null
              ? null
              : () => Navigator.pop(context, Expense(_title.text.trim(), _cat, _sub, _total, _paidBy, shares, DateTime.now().millisecondsSinceEpoch)),
        ),
      ]),
    );
  }
}

