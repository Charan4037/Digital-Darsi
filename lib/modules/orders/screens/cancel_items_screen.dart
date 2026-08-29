import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/order_history_model.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;

/// Lets the customer cancel one or more specific line items from a still-
/// pending order, instead of canceling the whole thing (see the "Cancel
/// Order" button on [OrderDetailScreen] for that). Canceling every item this
/// way has the same end result as a whole-order cancel — the backend flips
/// the order itself to "canceled" once nothing is left active.
class CancelItemsScreen extends StatefulWidget {
  final OrderHistoryEntry order;
  const CancelItemsScreen({super.key, required this.order});

  @override
  State<CancelItemsScreen> createState() => _CancelItemsScreenState();
}

class _CancelItemsScreenState extends State<CancelItemsScreen> {
  late final List<OrderHistoryItem> _cancelable;
  late List<bool> _selected;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _cancelable = widget.order.items.where((i) => !i.isFullyCanceled).toList();
    // Starts with nothing selected — unlike the refund screen's "select all
    // by default", canceling is the more consequential/less reversible
    // action here, so an explicit pick avoids an accidental full cancel.
    _selected = List.filled(_cancelable.length, false);
  }

  int get _selectedCount => _selected.where((s) => s).length;

  Future<void> _submit() async {
    if (_selectedCount == 0) {
      _showSnack('Select at least one item to cancel.', isError: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Item(s)'),
        content: Text(
          'Cancel $_selectedCount item(s) from this order? This cannot be undone.'
          '${_selectedCount == _cancelable.length ? ' Since this is every remaining item, the whole order will be canceled.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final items = <Map<String, dynamic>>[];
      for (var i = 0; i < _cancelable.length; i++) {
        if (_selected[i]) {
          final item = _cancelable[i];
          if (item.id != null) {
            items.add({'orderItemId': item.id, 'qty': item.remainingQty});
          }
        }
      }

      final (success, message, _) = await ApiService().cancelOrderItems(
        widget.order.orderId!,
        items,
      );

      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(message ?? 'Item(s) canceled.'),
          backgroundColor: AppColors.successColor,
          duration: const Duration(seconds: 4),
        ));
      } else {
        _showSnack(message ?? 'Failed to cancel item(s).', isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? AppColors.errorColor : AppColors.successColor,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final alreadyCanceled = widget.order.items.where((i) => i.isFullyCanceled).toList();

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Cancel Item(s)',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _orderHeader(),
            const SizedBox(height: 20),
            _sectionTitle('Select Item(s) to Cancel'),
            const SizedBox(height: 8),
            if (_cancelable.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No cancelable items left on this order.',
                  style: TextStyle(fontSize: 13, color: AppColors.secondaryTextColor),
                ),
              )
            else
              _itemSelector(),
            if (alreadyCanceled.isNotEmpty) ...[
              const SizedBox(height: 20),
              _sectionTitle('Already Canceled'),
              const SizedBox(height: 8),
              _alreadyCanceledList(alreadyCanceled),
            ],
            const SizedBox(height: 32),
            if (_cancelable.isNotEmpty) _submitButton(),
          ],
        ),
      ),
    );
  }

  Widget _orderHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order',
            style: TextStyle(fontSize: 12, color: AppColors.secondaryTextColor, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            '#${widget.order.incrementId}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textColor),
          ),
        ],
      ),
    );
  }

  Widget _itemSelector() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: List.generate(_cancelable.length, (i) {
          final item = _cancelable[i];
          return CheckboxListTile(
            value: _selected[i],
            onChanged: (v) => setState(() => _selected[i] = v!),
            activeColor: AppColors.errorColor,
            title: Text(
              item.name,
              style: const TextStyle(fontSize: 14, color: AppColors.textColor),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              'Qty: ${item.remainingQty}  •  ${item.formattedTotal ?? formatInr(item.total)}',
              style: const TextStyle(fontSize: 12, color: AppColors.secondaryTextColor),
            ),
          );
        }),
      ),
    );
  }

  Widget _alreadyCanceledList(List<OrderHistoryItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: items.map((item) {
          return ListTile(
            leading: const Icon(Icons.cancel_outlined, color: AppColors.secondaryTextColor, size: 20),
            title: Text(
              item.name,
              style: const TextStyle(fontSize: 14, color: AppColors.secondaryTextColor),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: const Text('Canceled', style: TextStyle(fontSize: 12, color: AppColors.secondaryTextColor)),
          );
        }).toList(),
      ),
    );
  }

  Widget _submitButton() {
    return Material(
      color: AppColors.errorColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _submitting ? null : _submit,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          alignment: Alignment.center,
          child: _submitting
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                )
              : Text(
                  _selectedCount > 0 ? 'Cancel $_selectedCount Item(s)' : 'Cancel Selected Item(s)',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.3),
                ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textColor),
    );
  }
}
