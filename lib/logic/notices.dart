import '../models/models.dart';

/// What a notice says: about a reservation (US-19), or about a request to
/// a professional (US-29).
enum NoticeKind { accepted, rejected, expiringSoon, expired, bookingAccepted, bookingRejected, bookingExpired, bookingDone }

/// An in-app notification about one of the customer's reservations or
/// professional requests. Exactly one of [reservation] and [booking] is set.
class AppNotice {
  const AppNotice({this.reservation, this.booking, required this.kind, required this.at})
      : assert((reservation == null) != (booking == null));
  final Reservation? reservation;
  final Booking? booking;
  final NoticeKind kind;

  /// When it happened, which orders the list.
  final DateTime at;

  /// Stable, so "seen" survives restarts.
  String get id => '${reservation?.id ?? booking!.id}:${kind.name}';
}

/// The reminder comes this long before the hold ends (US-19 AC-02).
const remindBefore = Duration(hours: 6);

/// Notices for [mine] (the customer's reservations) at [now], newest first.
///
/// Push needs Cloud Functions (paid plan), so notices are worked out on the
/// device from the reservation itself: accepted and rejected from the
/// nursery's answer, and the reminder and expiry from acceptedAt + 48 hours.
List<AppNotice> reservationNotices(Iterable<Reservation> mine, DateTime now) {
  final out = <AppNotice>[];
  for (final r in mine) {
    switch (r.status) {
      case ReservationStatus.rejected:
        out.add(AppNotice(reservation: r, kind: NoticeKind.rejected, at: r.rejectedAt ?? r.createdAt));
      case ReservationStatus.accepted || ReservationStatus.pickedUp:
        final accepted = r.acceptedAt;
        if (accepted == null) continue;
        out.add(AppNotice(reservation: r, kind: NoticeKind.accepted, at: accepted));
        if (r.status == ReservationStatus.pickedUp) continue;
        final ends = r.expiresAt!;
        final remind = ends.subtract(remindBefore);
        // Once the hold has ended, the expiry replaces the reminder.
        if (!now.isBefore(ends)) {
          out.add(AppNotice(reservation: r, kind: NoticeKind.expired, at: ends));
        } else if (!now.isBefore(remind)) {
          out.add(AppNotice(reservation: r, kind: NoticeKind.expiringSoon, at: remind));
        }
      case ReservationStatus.pending:
        continue;
    }
  }
  return out..sort((a, b) => b.at.compareTo(a.at));
}

/// Notices for [mine] (the customer's professional requests) at [now],
/// newest first: accepted with a price or rejected (US-30), or not answered
/// within 24 hours (US-29 AC-02, OD-07).
List<AppNotice> bookingNotices(Iterable<Booking> mine, DateTime now) => [
      for (final b in mine)
        if (b.isExpired(now))
          AppNotice(booking: b, kind: NoticeKind.bookingExpired, at: b.respondBy)
        else if (b.status == BookingStatus.accepted)
          AppNotice(booking: b, kind: NoticeKind.bookingAccepted, at: b.acceptedAt ?? b.createdAt)
        else if (b.status == BookingStatus.rejected)
          AppNotice(booking: b, kind: NoticeKind.bookingRejected, at: b.rejectedAt ?? b.createdAt)
        // US-32: the job is done; the customer is asked to confirm and rate.
        else if (b.status == BookingStatus.done || b.status == BookingStatus.confirmed) ...[
          AppNotice(booking: b, kind: NoticeKind.bookingAccepted, at: b.acceptedAt ?? b.createdAt),
          if (b.doneAt != null) AppNotice(booking: b, kind: NoticeKind.bookingDone, at: b.doneAt!),
        ],
    ]..sort((a, b) => b.at.compareTo(a.at));
