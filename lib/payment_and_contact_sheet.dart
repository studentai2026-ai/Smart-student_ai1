import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PaymentAndContactSheet extends StatelessWidget {
  const PaymentAndContactSheet({
    super.key,
    this.subscriptionPrice = '30,000 جنيه / شهرياً',
    this.paymentMethod = 'بنكك (Bankak) / محفظة إلكترونية',
    this.accountNumber = '6321916',
    this.accountHolder = 'محمد العباس آدم كوكو إسماعيل ',
    this.whatsappOrPhone = '0910250906',
    this.contactChannel = 'Mohammedalbas652@gmail.com ',
    this.activationNote =
        'بعد إتمام التحويل، أرسل صورة الإشعار مع بياناتك داخل التطبيق لتأكيد الدفع واستلام كود التفعيل.',
  });

  final String subscriptionPrice;
  final String paymentMethod;
  final String accountNumber;
  final String accountHolder;
  final String whatsappOrPhone;
  final String contactChannel;
  final String activationNote;

  static void show(
    BuildContext context, {
    String? subscriptionPrice,
    String? paymentMethod,
    String? accountNumber,
    String? accountHolder,
    String? whatsappOrPhone,
    String? contactChannel,
    String? activationNote,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => PaymentAndContactSheet(
        subscriptionPrice: subscriptionPrice ?? '30,000 جنيه / شهرياً',
        paymentMethod: paymentMethod ?? 'بنكك (Bankak) / محفظة إلكترونية',
        accountNumber: accountNumber?? '6321916',
        accountHolder: accountHolder ?? 'محمد العباس آدم كوكو إسماعيل ',
        whatsappOrPhone: whatsappOrPhone ?? '0910250906',
        contactChannel:
            contactChannel ?? 'Mohammedalbas652@gmail.com ',
        activationNote: activationNote ??
            'بعد إتمام التحويل، أرسل صورة الإشعار مع بياناتك داخل التطبيق لتأكيد الدفع واستلام كود التفعيل.',
      ),
    );
  }

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم نسخ $label'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildInfoTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String value,
    bool copyable = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(value),
        trailing: copyable
            ? IconButton(
                tooltip: 'نسخ',
                icon: const Icon(Icons.copy),
                onPressed: () => _copy(context, title, value),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'طريقة الدفع والتواصل',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'بيانات الدفع',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                _buildInfoTile(
                  context: context,
                  icon: Icons.sell,
                  title: 'سعر الباقة المميزة',
                  value: subscriptionPrice,
                  copyable: true,
                ),
                _buildInfoTile(
                  context: context,
                  icon: Icons.payments,
                  title: 'وسيلة الدفع',
                  value: paymentMethod,
                ),
                _buildInfoTile(
                  context: context,
                  icon: Icons.account_balance_wallet,
                  title: 'رقم الحساب / المحفظة',
                  value: accountNumber,
                  copyable: true,
                ),
                _buildInfoTile(
                  context: context,
                  icon: Icons.person,
                  title: 'اسم صاحب الحساب',
                  value: accountHolder,
                  copyable: true,
                ),
                const SizedBox(height: 8),
                const Text(
                  'بيانات التواصل لتأكيد الدفع',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                _buildInfoTile(
                  context: context,
                  icon: Icons.phone_android,
                  title: 'واتساب / رقم التواصل',
                  value: whatsappOrPhone,
                  copyable: true,
                ),
                _buildInfoTile(
                  context: context,
                  icon: Icons.alternate_email,
                  title: 'وسيلة تواصل إضافية',
                  value: contactChannel,
                  copyable: true,
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Text(
                    activationNote,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('تم'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
