import 'dart:convert';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: const FirebaseOptions(
    apiKey: 'AIzaSyChvqce3WYup2JC1Stt-OyqiXBYSsVIFp8',
    authDomain: 'financa-15309.firebaseapp.com',
    projectId: 'financa-15309',
    storageBucket: 'financa-15309.firebasestorage.app',
    messagingSenderId: '945840931383',
    appId: '1:945840931383:web:4e7f6306135bbf5df135b2',
  ));
  runApp(const FinancaApp());
}

class TransactionEntry {
  final String id;
  final String description;
  final int cents;
  final bool income;
  final String category;
  final bool planned;
  final DateTime date;

  const TransactionEntry({
    required this.id,
    required this.description,
    required this.cents,
    required this.income,
    this.category = 'Outros',
    this.planned = false,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'cents': cents,
    'income': income,
    'category': category,
    'planned': planned,
    'date': date.toIso8601String(),
  };

  factory TransactionEntry.fromJson(Map<String, dynamic> json) => TransactionEntry(
    id: json['id'] as String,
    description: json['description'] as String,
    cents: json['cents'] as int,
    income: json['income'] as bool,
    category: json['category'] as String? ?? 'Outros',
    planned: json['planned'] as bool? ?? false,
    date: DateTime.parse(json['date'] as String),
  );
}

String money(int cents) {
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  final digits = (abs ~/ 100).toString();
  final grouped = digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
  return '$sign\u0052\u0024 $grouped,${(abs % 100).toString().padLeft(2, '0')}';
}

int? parseMoney(String input) {
  var value = input.trim().replaceAll('R\u0024', '').replaceAll(' ', '');
  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(value)) {
    value = value.replaceAll('.', '');
  }
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  final units = int.tryParse(parts.first);
  if (units == null || units > 9000000000000) return null;
  return units * 100 + (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
}

class FinanceItem {
  final String id, name;
  final int cents;
  final int? limit;
  final int? nextInvoice;
  const FinanceItem({required this.id, required this.name, required this.cents, this.limit, this.nextInvoice});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'cents': cents, 'limit': limit, 'nextInvoice': nextInvoice};
  factory FinanceItem.fromJson(Map<String, dynamic> j) => FinanceItem(
    id: j['id'] as String, name: j['name'] as String,
    cents: (j['cents'] as num).toInt(), limit: (j['limit'] as num?)?.toInt(), nextInvoice: (j['nextInvoice'] as num?)?.toInt());
}

class CardInstallment {
  final String id, cardId, description;
  final int totalCents, count;
  final DateTime firstMonth;
  const CardInstallment({required this.id, required this.cardId, required this.description,
    required this.totalCents, required this.count, required this.firstMonth});
  Map<String, dynamic> toJson() => {'id': id, 'cardId': cardId, 'description': description,
    'totalCents': totalCents, 'count': count, 'firstMonth': firstMonth.toIso8601String()};
  factory CardInstallment.fromJson(Map<String, dynamic> j) => CardInstallment(
    id: j['id'] as String, cardId: j['cardId'] as String, description: j['description'] as String,
    totalCents: (j['totalCents'] as num).toInt(), count: (j['count'] as num).toInt(),
    firstMonth: DateTime.parse(j['firstMonth'] as String));
  int amountFor(DateTime month) {
    final index = (month.year - firstMonth.year) * 12 + month.month - firstMonth.month;
    if (index < 0 || index >= count || count <= 0) return 0;
    final base = totalCents ~/ count;
    return base + (index < totalCents % count ? 1 : 0);
  }
}

class InvestmentItem {
  final String id, name, type;
  final int contributed, current;
  const InvestmentItem({required this.id, required this.name, required this.type,
    required this.contributed, required this.current});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'type': type,
    'contributed': contributed, 'current': current};
  factory InvestmentItem.fromJson(Map<String, dynamic> j) => InvestmentItem(
    id: j['id'] as String, name: j['name'] as String,
    type: j['type'] as String? ?? 'Outros',
    contributed: (j['contributed'] as num).toInt(),
    current: (j['current'] as num).toInt());
}

class PlannedContribution {
  final String id, name;
  final int cents;
  final DateTime date;
  final bool completed;
  const PlannedContribution({required this.id, required this.name, required this.cents,
    required this.date, this.completed = false});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'cents': cents,
    'date': date.toIso8601String(), 'completed': completed};
  factory PlannedContribution.fromJson(Map<String, dynamic> j) => PlannedContribution(
    id: j['id'] as String, name: j['name'] as String,
    cents: (j['cents'] as num).toInt(), date: DateTime.parse(j['date'] as String),
    completed: j['completed'] == true);
}

class FinancaApp extends StatefulWidget {
  const FinancaApp({super.key});
  @override
  State<FinancaApp> createState() => _FinancaAppState();
}

class _FinancaAppState extends State<FinancaApp> {
  final List<TransactionEntry> entries = [];
  final List<FinanceItem> cards = [];
  final List<FinanceItem> debts = [];
  final List<InvestmentItem> investments = [];
  final List<CardInstallment> installments = [];
  final List<PlannedContribution> plannedContributions = [];
  bool hidden = true;
  bool loaded = false;
  bool authReady = false;
  User? signedIn;
  String? cloudError;
  StreamSubscription<User?>? _authSubscription;
  int tab = 0;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (!mounted) return;
      setState(() { signedIn = user; authReady = true; loaded = false; cloudError = null; });
      entries.clear(); cards.clear(); debts.clear(); investments.clear(); installments.clear(); plannedContributions.clear();
      if (user != null) await _loadCloud(user.uid);
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _signIn() async {
    try {
      setState(() => cloudError = null);
      await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    } catch (_) {
      if (mounted) setState(() => cloudError = 'Não foi possível entrar. Confira os domínios autorizados no Firebase.');
    }
  }

  Future<void> _loadCloud(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      final data = doc.data() ?? <String, dynamic>{};
      setState(() {
        entries.addAll(((data['transactions'] as List?) ?? []).map(
          (e) => TransactionEntry.fromJson(Map<String, dynamic>.from(e as Map))));
        cards.addAll(((data['cards'] as List?) ?? []).map(
          (e) => FinanceItem.fromJson(Map<String, dynamic>.from(e as Map))));
        debts.addAll(((data['debts'] as List?) ?? []).map(
          (e) => FinanceItem.fromJson(Map<String, dynamic>.from(e as Map))));
        installments.addAll(((data['installments'] as List?) ?? []).map(
          (e) => CardInstallment.fromJson(Map<String, dynamic>.from(e as Map))));
        investments.addAll(((data['investments'] as List?) ?? []).map(
          (e) => InvestmentItem.fromJson(Map<String, dynamic>.from(e as Map))));
        plannedContributions.addAll(((data['plannedContributions'] as List?) ?? []).map(
          (e) => PlannedContribution.fromJson(Map<String, dynamic>.from(e as Map))));
        loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() { cloudError = 'Falha ao carregar. Confira as regras do Firestore.'; loaded = false; });
    }
  }

  Future<void> _syncCloud() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !loaded) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'transactions': entries.map((e) => e.toJson()).toList(),
        'cards': cards.map((e) => e.toJson()).toList(),
        'debts': debts.map((e) => e.toJson()).toList(),
        'investments': investments.map((e) => e.toJson()).toList(),
        'installments': installments.map((e) => e.toJson()).toList(),
        'plannedContributions': plannedContributions.map((e) => e.toJson()).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted && cloudError != null) setState(() => cloudError = null);
    } catch (_) {
      if (mounted) setState(() => cloudError = 'Não foi possível sincronizar. Confira sua conexão.');
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final decoded = jsonDecode(prefs.getString('transactions_v1') ?? '[]') as List;
      entries.addAll(decoded.map((e) => TransactionEntry.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) {
      // Preserve the stored value if parsing fails; do not overwrite it automatically.
    }
    try {
      cards.addAll((jsonDecode(prefs.getString('cards_v1') ?? '[]') as List).map((e) => FinanceItem.fromJson(Map<String, dynamic>.from(e as Map))));
      debts.addAll((jsonDecode(prefs.getString('debts_v1') ?? '[]') as List).map((e) => FinanceItem.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) { /* Preserve existing storage on read failure. */ }
    try {
      investments.addAll((jsonDecode(prefs.getString('investments_v1') ?? '[]') as List)
        .map((e) => InvestmentItem.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) { /* Preserve unreadable data. */ }
    try {
      installments.addAll((jsonDecode(prefs.getString('installments_v1') ?? '[]') as List)
        .map((e) => CardInstallment.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) { /* Keep unreadable stored data. */ }
    if (!mounted) return;
    setState(() {
      hidden = prefs.getBool('hidden_v1') ?? true;
      loaded = true;
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('transactions_v1', jsonEncode(entries.map((e) => e.toJson()).toList()));
    await _syncCloud();
  }

  Future<void> _saveWallet() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cards_v1', jsonEncode(cards.map((e) => e.toJson()).toList()));
    await prefs.setString('debts_v1', jsonEncode(debts.map((e) => e.toJson()).toList()));
    await prefs.setString('installments_v1', jsonEncode(installments.map((e) => e.toJson()).toList()));
    await _syncCloud();
  }

  static const List<String> _bankOptions = [
    'Nubank', 'C6 Bank', 'Itaú', 'Santander', 'Bradesco',
    'Banco do Brasil', 'Caixa Econômica Federal', 'Inter',
    'PicPay', 'Mercado Pago', 'Neon', 'BTG Pactual',
    'Sicredi', 'Sicoob', 'Banco PAN', 'Will Bank',
    'PagBank', 'Next', 'Original', 'Safra',
  ];

  Future<void> _editWallet({required bool isCard, FinanceItem? existing}) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final amount = TextEditingController(text: existing == null ? '' : money(existing.cents).replaceAll('R\u0024 ', ''));
    final limit = TextEditingController(text: existing?.limit == null ? '' : money(existing!.limit!).replaceAll('R\u0024 ', ''));
    final invoice = TextEditingController(text: existing?.nextInvoice == null ? '' : money(existing!.nextInvoice!).replaceAll('R\u0024 ', ''));
    String? error;
    String selectedBank = _bankOptions.contains(existing?.name) ? existing!.name : 'Outro banco';
    final navContext = _navigatorKey.currentContext;
    if (navContext == null) return;
    final result = await showDialog<FinanceItem>(context: navContext,
      builder: (dialogContext) => StatefulBuilder(builder: (c, update) => AlertDialog(
        backgroundColor: const Color(0xFF18242C),
        title: Text(isCard ? 'Cartão' : 'Dívida'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (isCard) ...[
            DropdownButtonFormField<String>(
              initialValue: selectedBank,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Instituição'),
              items: [..._bankOptions, 'Outro banco'].map((bank) =>
                DropdownMenuItem(value: bank, child: Text(bank, maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (bank) {
                if (bank == null) return;
                update(() {
                  selectedBank = bank;
                  if (bank != 'Outro banco') {
                    name.text = bank;
                  } else if (_bankOptions.contains(name.text)) {
                    name.clear();
                  }
                });
              },
            ),
            const SizedBox(height: 10),
          ],
          if (!isCard || selectedBank == 'Outro banco')
            TextField(controller: name, maxLength: 60,
              decoration: InputDecoration(labelText: isCard ? 'Nome do banco ou cartão' : 'Nome da dívida')),
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: isCard ? 'Valor utilizado (R\u0024)' : 'Saldo devedor (R\u0024)')),
          if (isCard) TextField(controller: invoice, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Próxima fatura (opcional)')),
          if (isCard) TextField(controller: limit, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Limite total (opcional)')),
          if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFFF8D91))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            final cents = parseMoney(amount.text);
            final max = limit.text.trim().isEmpty ? null : parseMoney(limit.text);
            final next = invoice.text.trim().isEmpty ? null : parseMoney(invoice.text);
            if (name.text.trim().isEmpty || cents == null || (isCard && limit.text.trim().isNotEmpty && max == null) || (isCard && invoice.text.trim().isNotEmpty && next == null)) {
              update(() => error = 'Informe nome e valores válidos.');
              return;
            }
            Navigator.pop(dialogContext, FinanceItem(
              id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
              name: name.text.trim(), cents: cents, limit: isCard ? max : null, nextInvoice: isCard ? next : null));
          }, child: const Text('Salvar')),
        ],
      )));
    if (!mounted || result == null) return;
    setState(() {
      final target = isCard ? cards : debts;
      target.removeWhere((e) => e.id == result.id);
      target.add(result);
    });
    await _saveWallet();
  }

  Future<void> _removeWallet(FinanceItem item, bool isCard) async {
    final navContext = _navigatorKey.currentContext;
    if (navContext == null) return;
    final confirm = await showDialog<bool>(context: navContext, builder: (c) => AlertDialog(
      title: const Text('Excluir cadastro?'), content: Text(item.name),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir')),
      ]));
    if (confirm != true || !mounted) return;
    setState(() {
      (isCard ? cards : debts).removeWhere((e) => e.id == item.id);
      if (isCard) installments.removeWhere((e) => e.cardId == item.id);
    });
    await _saveWallet();
  }

  int _installmentTotal(String cardId, DateTime month) => installments
    .where((e) => e.cardId == cardId)
    .fold<int>(0, (sum, e) => sum + e.amountFor(month));

  int _invoiceFor(FinanceItem card, DateTime month) {
    final automatic = _installmentTotal(card.id, month);
    final now = DateTime.now();
    // A manually entered current invoice may already include the purchases.
    if (month.year == now.year && month.month == now.month && card.nextInvoice != null) {
      return card.nextInvoice!;
    }
    return automatic;
  }

  Future<void> _addInstallment(FinanceItem card) async {
    final description = TextEditingController();
    final amount = TextEditingController();
    final count = TextEditingController(text: '1');
    DateTime firstMonth = DateTime(DateTime.now().year, DateTime.now().month);
    String? error;
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final result = await showDialog<CardInstallment>(context: ctx,
      builder: (dialog) => StatefulBuilder(builder: (context, update) => AlertDialog(
        title: Text('Parcelar no ${card.name}'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: description, maxLength: 60,
            decoration: const InputDecoration(labelText: 'Compra')),
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor total da compra (R\u0024)')),
          TextField(controller: count, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Número de parcelas')),
          const SizedBox(height: 10),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Primeira fatura'),
            subtitle: Text('${firstMonth.month.toString().padLeft(2, '0')}/${firstMonth.year}'),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final selected = await showDatePicker(context: dialog,
                initialDate: firstMonth, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (selected != null) update(() => firstMonth = DateTime(selected.year, selected.month));
            }),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.redAccent)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            final cents = parseMoney(amount.text);
            final number = int.tryParse(count.text.trim());
            if (description.text.trim().isEmpty || cents == null || cents <= 0 ||
                number == null || number < 1 || number > 120) {
              update(() => error = 'Informe compra, valor e 1 a 120 parcelas.');
              return;
            }
            Navigator.pop(dialog, CardInstallment(
              id: DateTime.now().microsecondsSinceEpoch.toString(), cardId: card.id,
              description: description.text.trim(), totalCents: cents, count: number,
              firstMonth: firstMonth));
          }, child: const Text('Salvar')),
        ],
      )));
    if (result == null || !mounted) return;
    setState(() => installments.add(result));
    await _saveWallet();
  }

  Future<void> _removeInstallment(CardInstallment item) async {
    setState(() => installments.removeWhere((e) => e.id == item.id));
    await _saveWallet();
  }

  Widget _walletSection(String title, List<FinanceItem> items, bool isCard) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
        IconButton(tooltip: isCard ? 'Cadastrar cartão' : 'Cadastrar dívida',
          onPressed: () => _editWallet(isCard: isCard), icon: const Icon(Icons.add_circle_outline, size: 23)),
      ]),
      if (items.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('Nenhum cadastro ainda.', style: TextStyle(color: Colors.white60))),
      for (final item in items)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: const Color(0xFF18242C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFF253A3D),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(isCard ? Icons.credit_card_outlined : Icons.receipt_long_outlined,
                  color: const Color(0xFF37D69B), size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              PopupMenuButton<String>(tooltip: 'Opções', iconSize: 21,
                onSelected: (v) => v == 'edit'
                  ? _editWallet(isCard: isCard, existing: item) : _removeWallet(item, isCard),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Excluir')),
                ]),
            ]),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(isCard ? 'Utilizado' : 'Saldo devedor',
                  style: const TextStyle(fontSize: 12, color: Colors.white60)),
                const SizedBox(height: 3),
                _amount(item.cents, size: 18),
              ])),
            if (isCard && item.limit != null) ...[
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  const Text('Disponível', style: TextStyle(fontSize: 12, color: Colors.white60)),
                  const SizedBox(height: 3),
                  _amount(item.limit! - item.cents, size: 18),
                ])),
              ],
            ]),
            if (isCard) ...[
              const SizedBox(height: 10),
              Row(children: [
                const Expanded(child: Text('Próxima fatura', style: TextStyle(fontSize: 13, color: Colors.white70))),
                SizedBox(width: 130, child: _amount(_invoiceFor(item, DateTime.now()), size: 17)),
              ]),
            ],
            if (isCard) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                onPressed: () => _addInstallment(item),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Adicionar compra parcelada'))),
              for (final purchase in installments.where((e) => e.cardId == item.id))
                Row(children: [
                  Expanded(child: Text(
                    '${purchase.description} • ${purchase.count}x • ${hidden ? '•••' : money(purchase.totalCents)}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70))),
                  IconButton(tooltip: 'Excluir parcelamento', onPressed: () => _removeInstallment(purchase),
                    icon: const Icon(Icons.delete_outline, size: 18)),
                ]),
              if (item.nextInvoice != null && installments.any((e) => e.cardId == item.id))
                const Text('Fatura manual prevalece neste mês para evitar cobrança duplicada.',
                  style: TextStyle(fontSize: 11, color: Colors.white60)),
            ],
            if (isCard && item.limit != null) ...[
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: item.limit! <= 0 ? 0.0 : (item.cents / item.limit!).clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: const Color(0xFF33434A),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF37D69B)),
                )),
              const SizedBox(height: 5),
              Align(alignment: Alignment.centerRight,
                child: Text('Limite total: ${hidden ? '••••••' : money(item.limit!)}',
                  style: const TextStyle(fontSize: 11, color: Colors.white60))),
            ],
          ]),
        ),
    ]);

  Widget _walletView() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Carteira', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    const Text('Cartões e dívidas são acompanhados separadamente das receitas e despesas.',
      style: TextStyle(color: Colors.white60)),
    const SizedBox(height: 20),
    _walletSection('Cartões', cards, true),
    const SizedBox(height: 22),
    _walletSection('Dívidas', debts, false),
  ]);

  static const _investmentTypes = ['CDB', 'Tesouro Direto', 'Ações', 'FIIs', 'Criptomoedas', 'Fundos', 'Poupança', 'Outros'];

  Future<void> _saveInvestments() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('investments_v1', jsonEncode(investments.map((e) => e.toJson()).toList()));
    await _syncCloud();
  }

  Future<void> _editInvestment({InvestmentItem? existing}) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final invested = TextEditingController(text: existing == null ? '' : money(existing.contributed).replaceAll('R\u0024 ', ''));
    final current = TextEditingController(text: existing == null ? '' : money(existing.current).replaceAll('R\u0024 ', ''));
    String type = existing?.type ?? 'CDB';
    String? error;
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final result = await showModalBottomSheet<InvestmentItem>(
      context: ctx, isScrollControlled: true, useSafeArea: true,
      backgroundColor: const Color(0xFF18242C),
      builder: (sheet) => StatefulBuilder(builder: (context, update) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(sheet).bottom + 24),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(existing == null ? 'Novo investimento' : 'Editar investimento',
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(initialValue: _investmentTypes.contains(type) ? type : 'Outros',
            isExpanded: true, decoration: const InputDecoration(labelText: 'Tipo de investimento'),
            items: _investmentTypes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) { if (v != null) update(() => type = v); }),
          const SizedBox(height: 12),
          TextField(controller: name, maxLength: 70,
            decoration: const InputDecoration(labelText: 'Nome / instituição')),
          TextField(controller: invested, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Total aportado (R\u0024)')),
          TextField(controller: current, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor atual (R\u0024)')),
          const SizedBox(height: 8),
          const Text('Aporte é patrimônio transferido, não receita nem despesa.',
            style: TextStyle(color: Colors.white60, fontSize: 12)),
          if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFFF8D91))),
          const SizedBox(height: 16),
          FilledButton(onPressed: () {
            final a = parseMoney(invested.text);
            final b = parseMoney(current.text);
            if (name.text.trim().isEmpty || a == null || b == null) {
              update(() => error = 'Preencha nome e valores válidos.');
              return;
            }
            Navigator.pop(sheet, InvestmentItem(
              id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
              name: name.text.trim(), type: type, contributed: a, current: b));
          }, child: const Text('Salvar investimento')),
        ]))),
      ),
    );
    name.dispose(); invested.dispose(); current.dispose();
    if (!mounted || result == null) return;
    setState(() {
      investments.removeWhere((e) => e.id == result.id);
      investments.add(result);
    });
    await _saveInvestments();
  }

  Future<void> _removeInvestment(InvestmentItem item) async {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final confirm = await showDialog<bool>(context: ctx, builder: (dialog) => AlertDialog(
      title: const Text('Excluir investimento?'),
      content: Text(item.name),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Excluir')),
      ],
    ));
    if (confirm != true || !mounted) return;
    setState(() => investments.removeWhere((e) => e.id == item.id));
    await _saveInvestments();
  }

  Future<void> _savePlannedContributions() async {
    await _syncCloud();
  }

  Future<void> _addPlannedContribution() async {
    final name = TextEditingController(text: 'Aporte');
    final amount = TextEditingController();
    DateTime date = DateTime.now();
    String? error;
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final result = await showDialog<PlannedContribution>(context: ctx,
      builder: (dialog) => StatefulBuilder(builder: (context, update) => AlertDialog(
        title: const Text('Planejar aporte'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome do investimento')),
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor a reservar (R\u0024)')),
          ListTile(contentPadding: EdgeInsets.zero, title: const Text('Data planejada'),
            subtitle: Text('${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}'),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: () async {
              final picked = await showDatePicker(context: dialog, initialDate: date,
                firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (picked != null) update(() => date = picked);
            }),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.redAccent)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            final cents = parseMoney(amount.text);
            if (name.text.trim().isEmpty || cents == null || cents <= 0) {
              update(() => error = 'Informe um nome e um valor maior que zero.');
              return;
            }
            Navigator.pop(dialog, PlannedContribution(
              id: DateTime.now().microsecondsSinceEpoch.toString(), name: name.text.trim(),
              cents: cents, date: date));
          }, child: const Text('Reservar')),
        ],
      )));
    if (result == null || !mounted) return;
    setState(() => plannedContributions.add(result));
    await _savePlannedContributions();
  }

  Future<void> _completePlannedContribution(PlannedContribution item) async {
    if (item.completed) return;
    setState(() {
      final index = plannedContributions.indexWhere((e) => e.id == item.id);
      if (index < 0) return;
      plannedContributions[index] = PlannedContribution(
        id: item.id, name: item.name, cents: item.cents, date: item.date, completed: true);
      final investmentIndex = investments.indexWhere((e) => e.name == item.name);
      if (investmentIndex >= 0) {
        final previous = investments[investmentIndex];
        investments[investmentIndex] = InvestmentItem(
          id: previous.id, name: previous.name, type: previous.type,
          contributed: previous.contributed + item.cents,
          current: previous.current + item.cents);
      } else {
        investments.add(InvestmentItem(id: 'aporte-${item.id}', name: item.name,
          type: 'Outros', contributed: item.cents, current: item.cents));
      }
    });
    await _saveInvestments();
  }

  Future<void> _deletePlannedContribution(PlannedContribution item) async {
    if (item.completed) return;
    setState(() => plannedContributions.removeWhere((e) => e.id == item.id));
    await _savePlannedContributions();
  }

  Widget _investmentsView() {
    final total = investments.fold<int>(0, (total, e) => total + e.current);
    final principal = investments.fold<int>(0, (total, e) => total + e.contributed);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Investimentos', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
        IconButton(tooltip: 'Adicionar investimento', onPressed: () => _editInvestment(),
          icon: const Icon(Icons.add_circle_outline)),
      ]),
      const SizedBox(height: 14),
      FilledButton.icon(onPressed: _addPlannedContribution,
        icon: const Icon(Icons.event_note_outlined), label: const Text('Planejar aporte futuro')),
      const SizedBox(height: 12),
      for (final plan in plannedContributions) Card(
        color: const Color(0xFF18242C), child: Padding(
          padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(plan.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(plan.completed ? 'Aporte realizado' : 'Reservado • ${plan.date.day}/${plan.date.month}/${plan.date.year}',
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
            ])),
            _amount(plan.cents, size: 16),
            if (!plan.completed) PopupMenuButton<String>(onSelected: (action) =>
              action == 'complete' ? _completePlannedContribution(plan) : _deletePlannedContribution(plan),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'complete', child: Text('Confirmar aporte')),
                PopupMenuItem(value: 'delete', child: Text('Cancelar reserva')),
              ]),
          ]))),
      const SizedBox(height: 14),
      Container(padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xFF18242C), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Patrimônio investido', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 8),
          _amount(total, size: 32),
          const Divider(height: 28),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Total aportado', style: TextStyle(color: Colors.white60, fontSize: 12)),
              _amount(principal, size: 18),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Variação acumulada', style: TextStyle(color: Colors.white60, fontSize: 12)),
              _amount(total - principal, size: 18),
            ])),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Valores informados manualmente, separados do saldo disponível.',
        style: TextStyle(fontSize: 12, color: Colors.white60)),
      const SizedBox(height: 20),
      if (investments.isEmpty)
        const Text('Adicione seu primeiro investimento.', style: TextStyle(color: Colors.white70)),
      for (final item in investments)
        Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF18242C), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            const Icon(Icons.trending_up, color: Color(0xFF37D69B)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(item.type, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ])),
            const SizedBox(width: 8),
            SizedBox(width: 115, child: _amount(item.current, size: 17)),
            PopupMenuButton<String>(onSelected: (v) => v == 'edit'
              ? _editInvestment(existing: item) : _removeInvestment(item),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Editar')),
                PopupMenuItem(value: 'delete', child: Text('Excluir')),
              ]),
          ]),
        ),
    ]);
  }

  Future<void> _togglePrivacy() async {
    setState(() => hidden = !hidden);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hidden_v1', hidden);
  }

  static const _incomeCategories = ['Salário', 'Renda extra', 'Férias', '13º salário', 'Bônus', 'Reembolso', 'Outros'];
  static const _expenseCategories = ['Alimentação', 'Moradia', 'Contas', 'Transporte', 'Saúde', 'Compras', 'Lazer', 'Outros'];

  Future<void> _edit({TransactionEntry? existing}) async {
    final name = TextEditingController(text: existing?.description ?? '');
    final amount = TextEditingController(text: existing == null ? '' : money(existing.cents).replaceAll('R\u0024 ', ''));
    bool income = existing?.income ?? false;
    String category = existing?.category ?? 'Outros';
    bool planned = existing?.planned ?? false;
    String? error;
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) return;
    final result = await showModalBottomSheet<TransactionEntry>(
      context: navigatorContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF18242C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, update) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(existing == null ? 'Adicionar transação' : 'Editar transação',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Despesa')),
              ButtonSegment(value: true, label: Text('Receita')),
            ],
            selected: {income},
            onSelectionChanged: (v) => update(() { income = v.first; if (!(income ? _incomeCategories : _expenseCategories).contains(category)) category = 'Outros'; })),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: (income ? _incomeCategories : _expenseCategories).contains(category) ? category : 'Outros',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Categoria', border: OutlineInputBorder()),
            items: (income ? _incomeCategories : _expenseCategories)
              .map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
            onChanged: (value) { if (value != null) update(() => category = value); },
          ),
          const SizedBox(height: 12),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Lançamento futuro'),
            subtitle: const Text('Não contabilizar no saldo até ser confirmado'),
            value: planned,
            onChanged: (value) => update(() => planned = value),
          ),
          const SizedBox(height: 14),
          TextField(controller: name, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Descrição', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor (R\u0024)', hintText: 'Ex.: 20,00', border: OutlineInputBorder())),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text(error!, style: const TextStyle(color: Color(0xFFFF8D91)))),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              final cents = parseMoney(amount.text);
              if (name.text.trim().isEmpty || cents == null || cents <= 0) {
                update(() => error = 'Informe uma descrição e um valor válido.');
                return;
              }
              Navigator.of(sheetContext).pop(TransactionEntry(
                id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                description: name.text.trim(), cents: cents, income: income,
                category: category, planned: planned,
                date: existing?.date ?? DateTime.now()));
            },
            child: const Padding(padding: EdgeInsets.all(12), child: Text('Salvar transação'))),
        ]))),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      entries.removeWhere((e) => e.id == result.id);
      entries.add(result);
    });
    await _save();
  }

  Future<void> _delete(TransactionEntry entry) async {
    setState(() => entries.removeWhere((e) => e.id == entry.id));
    await _save();
  }

  Widget _amount(int cents, {double size = 28}) => LayoutBuilder(builder: (context, constraints) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(hidden ? 'R\u0024 ••••••••' : money(cents), maxLines: 1, softWrap: false,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthly = entries.where((e) => e.date.year == now.year && e.date.month == now.month).toList();
    final income = monthly.where((e) => e.income && !e.planned).fold<int>(0, (total, e) => total + e.cents);
    final expenses = monthly.where((e) => !e.income && !e.planned).fold<int>(0, (total, e) => total + e.cents);
    final plannedIncome = monthly.where((e) => e.income && e.planned).fold<int>(0, (total, e) => total + e.cents);
    final plannedExpenses = monthly.where((e) => !e.income && e.planned).fold<int>(0, (total, e) => total + e.cents);
    final sorted = [...monthly]..sort((a, b) => b.date.compareTo(a.date));
    final pendingInvoices = cards.where((c) => _invoiceFor(c, now) > 0).toList();
    final pendingTotal = pendingInvoices.fold<int>(0, (total, c) => total + _invoiceFor(c, now));
    final reservedContributions = plannedContributions.where((p) => !p.completed && p.date.year == now.year && p.date.month == now.month)
      .fold<int>(0, (total, p) => total + p.cents);
    final completedContributions = plannedContributions.where((p) => p.completed && p.date.year == now.year && p.date.month == now.month)
      .fold<int>(0, (total, p) => total + p.cents);
    final availableAfterCommitments = income - expenses + plannedIncome - plannedExpenses - pendingTotal - reservedContributions - completedContributions;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      title: 'Finança',
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF37D69B), brightness: Brightness.dark),
        scaffoldBackgroundColor: const Color(0xFF0C141A)),
      home: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(backgroundColor: const Color(0xFF0C141A), title: const Text('Finança', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)), actions: [
          if (signedIn != null) IconButton(tooltip: 'Sair da conta', onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout_outlined)),
          if (signedIn != null && tab != 2 && tab != 3) IconButton(tooltip: 'Adicionar transação', onPressed: () => _edit(), icon: const Icon(Icons.add_circle_outline)),
          if (signedIn != null) IconButton(tooltip: hidden ? 'Mostrar valores' : 'Ocultar valores',
            onPressed: _togglePrivacy, icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
        ]),
        body: !authReady ? const Center(child: CircularProgressIndicator())
          : signedIn == null ? Center(child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.account_balance_wallet_outlined, size: 52, color: Color(0xFF37D69B)),
                const SizedBox(height: 18),
                const Text('Suas finanças, sempre salvas', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                const SizedBox(height: 10),
                const Text('Entre com Google para acessar seus dados em qualquer dispositivo.', textAlign: TextAlign.center),
                const SizedBox(height: 22),
                FilledButton.icon(onPressed: _signIn, icon: const Icon(Icons.login), label: const Text('Entrar com Google')),
                if (cloudError != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(cloudError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.orangeAccent))),
              ]),
            ))
          : !loaded ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (cloudError != null) ...[
                Padding(padding: const EdgeInsets.all(24), child: Text(cloudError!, textAlign: TextAlign.center)),
                FilledButton(onPressed: () => _loadCloud(signedIn!.uid), child: const Text('Tentar novamente')),
              ] else const CircularProgressIndicator(),
            ]))
          : SafeArea(child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            if (cloudError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(cloudError!, style: const TextStyle(color: Colors.orangeAccent))),
            if (tab == 2) _walletView(),
            if (tab == 3) _investmentsView(),
            if (tab < 2) ...[
            Text(tab == 0 ? 'Resumo do mês' : 'Transações', style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w700)),
            const SizedBox(height: 18),
            Card(color: const Color(0xFF18242C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF37D69B), size: 19), const SizedBox(width: 8), Text(tab == 0 ? 'Livre após compromissos' : 'Saldo realizado do mês', style: const TextStyle(color: Colors.white70))]),
              const SizedBox(height: 10), _amount(tab == 0 ? availableAfterCommitments : income - expenses, size: 36),
              if (tab == 0) ...[
                const SizedBox(height: 7),
                const Text('Estimativa: receitas menos lançamentos e contas previstas.', style: TextStyle(fontSize: 12, color: Colors.white60)),
                const Divider(height: 26),
                Row(children: [
                  const Expanded(child: Text('Receitas do mês', style: TextStyle(color: Color(0xFF37D69B)))),
                  SizedBox(width: 140, child: _amount(income + plannedIncome, size: 19)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  const Expanded(child: Text('Compromissos do mês', style: TextStyle(color: Color(0xFFFF8D91)))),
                  SizedBox(width: 140, child: _amount(expenses + plannedExpenses + pendingTotal + reservedContributions + completedContributions, size: 19)),
                ]),
                if (debts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Dívidas cadastradas na Carteira não são pagamentos confirmados nem entram automaticamente neste mês.',
                    style: const TextStyle(fontSize: 11, color: Colors.white60)),
                ],
              ] else ...[
                const Divider(height: 26),
                const Text('Receitas registradas', style: TextStyle(color: Color(0xFF37D69B))),
                _amount(income, size: 22),
                const SizedBox(height: 12),
                const Text('Saídas registradas', style: TextStyle(color: Color(0xFFFF8D91))),
                _amount(expenses, size: 22),
              ],
            ]))),
            if (tab == 0 && (pendingInvoices.isNotEmpty || plannedExpenses > 0 || debts.isNotEmpty || reservedContributions > 0 || completedContributions > 0)) ...[
              const SizedBox(height: 12),
              Card(color: const Color(0xFF18242C),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: ExpansionTile(
                  title: const Text('Ver contas e detalhes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Faturas, despesas previstas e dívidas'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final card in pendingInvoices) Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Expanded(child: Text('Fatura ${card.name}')),
                        _amount(_invoiceFor(card, now), size: 15),
                      ]),
                    ),
                    if (plannedExpenses > 0) Row(children: [
                      const Expanded(child: Text('Outras despesas previstas')),
                      _amount(plannedExpenses, size: 15),
                    ]),
                    for (final plan in plannedContributions.where((p) => p.date.year == now.year && p.date.month == now.month)) Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Expanded(child: Text('Aporte ${plan.name} (${plan.completed ? 'realizado' : 'reservado'})')),
                        _amount(plan.cents, size: 15),
                      ])),
                    if (debts.isNotEmpty) ...[
                      const Divider(height: 22),
                      const Align(alignment: Alignment.centerLeft, child: Text('Dívidas cadastradas (fora do cálculo)', style: TextStyle(fontSize: 12, color: Colors.white60))),
                      for (final debt in debts) Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text(debt.name)),
                          _amount(debt.cents, size: 15),
                        ]),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const Text('Movimentações', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            if (sorted.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Text('Nenhuma movimentação neste mês.')),
            for (final entry in sorted) Card(color: const Color(0xFF18242C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), child: ListTile(
              title: Text(entry.description, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${entry.category} • ${entry.planned ? 'Previsto • ' : ''}${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}', maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: SizedBox(width: 130, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(child: _amount(entry.income ? entry.cents : -entry.cents, size: 15)),
                PopupMenuButton<String>(onSelected: (action) => action == 'edit' ? _edit(existing: entry) : _delete(entry),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Editar')),
                    PopupMenuItem(value: 'delete', child: Text('Excluir')),
                  ]),
              ])),
            )),
            ],
          ],
        )),
        bottomNavigationBar: signedIn == null ? null : NavigationBar(backgroundColor: const Color(0xFF152128), selectedIndex: tab, onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Início'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Transações'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Carteira'),
            NavigationDestination(icon: Icon(Icons.trending_up_outlined), label: 'Investir'),
          ]),
      ),
    );
  }
}
