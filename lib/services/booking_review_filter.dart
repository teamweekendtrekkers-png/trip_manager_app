import 'dart:convert';

num? validReceipt(String input, num total) {
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(input)) return null;
  final amount = num.tryParse(input);
  return amount != null && amount > 0 && amount <= total ? amount : null;
}

num? verifiedReceipt(Map booking) {
  final amount = num.tryParse(booking['amount_paid'].toString());
  return amount != null && amount > 0 ? amount : null;
}

enum BookingReviewFilter {
  all('All'), pending('Pending'), verified('Verified'),
  rejected('Rejected'), requests('Requests'),
  duplicates('Duplicates'), deleted('Deleted');
  const BookingReviewFilter(this.label);
  final String label;
}

Map? bookingPaymentReport(Map booking) {
  final text = booking['special_requests']?.toString() ?? '';
  if (!text.startsWith('[TWT_PAYMENT:')) return null;
  final end = text.indexOf(']\n');
  if (end < 0) return null;
  try {
    final value = jsonDecode(text.substring(13, end));
    return value is Map ? value : null;
  } catch (_) { return null; }
}

bool matchesBookingReview(Map booking, BookingReviewFilter filter) {
  final folder=booking['queue_folder']??'active';
  if(filter==BookingReviewFilter.duplicates||filter==BookingReviewFilter.deleted)return folder==filter.name;
  if(folder!='active')return false;
  if (filter == BookingReviewFilter.all) return true;
  final report = bookingPaymentReport(booking);
  if (filter == BookingReviewFilter.requests) return report == null;
  return report != null &&
      (booking['payment_review_status'] ?? 'pending') == filter.name;
}
