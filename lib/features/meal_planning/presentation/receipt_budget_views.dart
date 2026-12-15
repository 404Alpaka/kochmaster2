part of 'planning_page.dart';

extension _ReceiptBudgetViews on _PlanningPageState {
  List<Map<String, dynamic>> get receiptExpensesForWeek => receiptExpenses
      .values
      .where((row) => row['week'] == dateKey(week))
      .toList();
  double get receiptExpenseTotal =>
      receiptExpensesForWeek.fold<int>(
        0,
        (total, row) => total + (row['amountCents'] as num).toInt(),
      ) /
      100;

  int? get validReceiptExpense {
    final text = receiptExpenseAmount.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text)) return null;
    final amount = double.tryParse(text);
    if (amount == null || !amount.isFinite || amount <= 0 || amount > 1000000) {
      return null;
    }
    return (amount * 100).round();
  }

  Widget receiptBudgetReview() => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton.icon(
            key: const ValueKey('receipt-purchase-week'),
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(
              'Einkaufswoche ab ${displayDate(receiptExpenseWeek ?? week)}',
            ),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: receiptExpenseWeek ?? week,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted) {
                updateUi(() {
                  receiptExpenseWeek = mondayOf(picked);
                  receiptResolved = false;
                });
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Zum Wochenbudget hinzufügen'),
            subtitle: const Text(
              'Betrag und Woche prüfen. Rabatte, Pfand oder nicht erkannte Artikel bei Bedarf im Betrag korrigieren.',
            ),
            value: receiptRecordExpense,
            onChanged: (value) => updateUi(() {
              receiptRecordExpense = value;
              receiptResolved = false;
            }),
          ),
          if (receiptRecordExpense) ...[
            TextFormField(
              key: ValueKey('receipt-expense-$receiptFingerprint'),
              initialValue: receiptExpenseAmount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Bestätigter Bonbetrag in €',
                errorText: validReceiptExpense == null
                    ? 'Bitte einen positiven Betrag mit höchstens zwei Nachkommastellen eingeben.'
                    : null,
              ),
              onChanged: (value) => updateUi(() {
                receiptExpenseAmount = value;
                receiptResolved = false;
              }),
            ),
            Text(
              'Der Betrag enthält alle erkannten Artikelpreise, auch abgewählte Vorratsartikel. Er wird einmalig als Bon erfasst.',
              style: muted,
            ),
          ],
        ],
      ),
    ),
  );
}
