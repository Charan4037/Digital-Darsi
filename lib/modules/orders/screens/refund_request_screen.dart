import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/order_history_model.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;

class RefundRequestScreen extends StatefulWidget {
  final OrderHistoryEntry order;
  const RefundRequestScreen({super.key, required this.order});

  @override
  State<RefundRequestScreen> createState() => _RefundRequestScreenState();
}

class _RefundRequestScreenState extends State<RefundRequestScreen> {
  static const _reasons = [
    'Product is damaged',
    'Wrong item received',
    'Item not as described',
    'Did not receive the order',
    'Changed my mind',
    'Other',
  ];

  String? _selectedReason;
  final _otherController = TextEditingController();
  bool _refundAll = true;
  late final List<bool> _selectedItems;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedItems = List.filled(widget.order.items.length, true);
  }

  @override
  void dispose() {
    _otherController.dispose();
    super.dispose();
  }

  String get _effectiveReason {
    if (_selectedReason == 'Other') return _otherController.text.trim();
    return _selectedReason ?? '';
  }

  Future<void> _submit() async {
    if (_selectedReason == null) {
      _showSnack('Please select a reason for the refund.', isError: true);
      return;
    }
    if (_selectedReason == 'Other' && _otherController.text.trim().isEmpty) {
      _showSnack('Please describe your reason.', isError: true);
      return;
    }
    if (!_refundAll && !_selectedItems.any((s) => s)) {
      _showSnack('Please select at least one item to refund.', isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      List<Map<String, dynamic>>? items;
      if (!_refundAll && widget.order.items.isNotEmpty) {
        items = [];
        for (var i = 0; i < widget.order.items.length; i++) {
          if (_selectedItems[i]) {
            final item = widget.order.items[i];
            if (item.id != null) {
              items.add({
                'orderItemId': item.id,
                'qty': item.quantity,
              });
            }
          }
        }
      }

      final (success, error) = await ApiService().requestRefund(
        widget.order.orderId!,
        _effectiveReason,
        items: items,
      );

      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Refund request submitted. We will review and get back to you.',
            ),
            backgroundColor: AppColors.successColor,
            duration: Duration(seconds: 4),
          ),
        );
      } else {
        _showSnack(error ?? 'Failed to submit refund request.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor:
          isError ? AppColors.errorColor : AppColors.successColor,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Request Refund',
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
            if (widget.order.items.isNotEmpty) ...[
              _sectionTitle('Items to Refund'),
              const SizedBox(height: 8),
              _refundScopeToggle(),
              const SizedBox(height: 8),
              if (!_refundAll) _itemSelector(),
              const SizedBox(height: 20),
            ],
            _sectionTitle('Reason for Refund'),
            const SizedBox(height: 8),
            _reasonSelector(),
            if (_selectedReason == 'Other') ...[
              const SizedBox(height: 12),
              _otherField(),
            ],
            const SizedBox(height: 32),
            _submitButton(),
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
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryTextColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '#${widget.order.incrementId}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Total: ${widget.order.formattedGrandTotal ?? formatInr(widget.order.grandTotal)}',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _refundScopeToggle() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          RadioListTile<bool>(
            value: true,
            groupValue: _refundAll,
            onChanged: (v) => setState(() => _refundAll = v!),
            title: const Text('Refund entire order'),
            activeColor: AppColors.primaryColor,
          ),
          RadioListTile<bool>(
            value: false,
            groupValue: _refundAll,
            onChanged: (v) => setState(() => _refundAll = v!),
            title: const Text('Refund specific items'),
            activeColor: AppColors.primaryColor,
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
        children: List.generate(widget.order.items.length, (i) {
          final item = widget.order.items[i];
          return CheckboxListTile(
            value: _selectedItems[i],
            onChanged: (v) => setState(() => _selectedItems[i] = v!),
            activeColor: AppColors.primaryColor,
            title: Text(
              item.name,
              style: const TextStyle(fontSize: 14, color: AppColors.textColor),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              'Qty: ${item.quantity}  •  ${item.formattedTotal ?? formatInr(item.total)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.secondaryTextColor,
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _reasonSelector() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: _reasons.map((r) {
          return RadioListTile<String>(
            value: r,
            groupValue: _selectedReason,
            onChanged: (v) => setState(() => _selectedReason = v),
            title: Text(
              r,
              style: const TextStyle(fontSize: 14, color: AppColors.textColor),
            ),
            activeColor: AppColors.primaryColor,
          );
        }).toList(),
      ),
    );
  }

  Widget _otherField() {
    return TextField(
      controller: _otherController,
      maxLines: 3,
      maxLength: 300,
      decoration: InputDecoration(
        hintText: 'Please describe your reason...',
        hintStyle: TextStyle(color: AppColors.secondaryTextColor),
        filled: true,
        fillColor: AppColors.surfaceColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.dividerColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.primaryColor),
        ),
      ),
    );
  }

  Widget _submitButton() {
    return Material(
      color: AppColors.primaryColor,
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
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text(
                  'Submit Refund Request',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.textColor,
      ),
    );
  }
}
