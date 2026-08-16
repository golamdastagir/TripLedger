import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

String formatMoney(double amount, String currencyCode) {
  final formatter = NumberFormat.simpleCurrency(
    name: currencyCode,
    decimalDigits: 2,
  );
  return formatter.format(amount);
}

String formatTimestamp(Timestamp? timestamp) {
  if (timestamp == null) return '';
  return formatDateTime(timestamp.toDate());
}

String formatDateTime(DateTime date) {
  return DateFormat('d MMM yyyy \u2022 hh:mm a').format(date);
}

String formatDate(Timestamp? timestamp) {
  if (timestamp == null) return '';
  return DateFormat('d MMM yyyy').format(timestamp.toDate());
}
