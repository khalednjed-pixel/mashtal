/// Domain models shared by the UI and the repositories.
///
/// Every model can be written to and read from JSON so the same shapes can
/// later be stored as Firestore documents (see docs/data-model.md).
library;

enum Role { customer, nursery, professional, admin }

/// Verification state of a nursery or professional (US-03).
enum PartnerStatus { pending, verified, suspended }

enum Placement { indoor, outdoor }

enum Sun { full, partial, shade }

enum Water { low, medium, high }

enum PlantCategory { tree, palm, shrub, climber, succulent, groundcover, grass, herb, houseplant }

enum ServiceType { planting, pruning, periodicCare, treatment }

T _enumByName<T extends Enum>(List<T> values, String name) => values.firstWhere((v) => v.name == name);

/// One species in the plant knowledge base (TF-06).
class Plant {
  const Plant({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.scientificName,
    required this.category,
    required this.placements,
    required this.sun,
    required this.water,
    required this.wateringEveryDays,
    required this.toxic,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.source,
    this.guideBacked = true,
    this.addedBy,
    this.wikiTitle,
    this.photo,
    this.guideSection,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String scientificName;
  final PlantCategory category;
  final Set<Placement> placements;
  final Sun sun;
  final Water water;
  final int wateringEveryDays;

  /// Toxic to children or pets (OD-10).
  final bool toxic;
  final String descriptionAr;
  final String descriptionEn;

  /// Where the record came from, e.g. the RCRC Manual of Riyadh Plants.
  final String source;

  /// False for plants outside the official guides (OD-03); the UI labels them.
  final bool guideBacked;

  /// Nursery that added this plant to the list, null for knowledge-base plants.
  final String? addedBy;

  /// Wikipedia article for the photo when it differs from [scientificName].
  final String? wikiTitle;

  /// Photo uploaded with a nursery-added plant, as base64 JPEG.
  final String? photo;

  /// Section of the guide this entry was taken from (US-10). Filled in as
  /// TF-06 checks each entry; until then the citation uses the plant type.
  final String? guideSection;

  bool get isCustom => addedBy != null;

  /// Fields the admin can edit in the knowledge base (US-14).
  Plant copyWith({Set<Placement>? placements, Sun? sun, Water? water, int? wateringEveryDays, bool? toxic}) => Plant(
        id: id,
        nameAr: nameAr,
        nameEn: nameEn,
        scientificName: scientificName,
        category: category,
        placements: placements ?? this.placements,
        sun: sun ?? this.sun,
        water: water ?? this.water,
        wateringEveryDays: wateringEveryDays ?? this.wateringEveryDays,
        toxic: toxic ?? this.toxic,
        descriptionAr: descriptionAr,
        descriptionEn: descriptionEn,
        source: source,
        guideBacked: guideBacked,
        addedBy: addedBy,
        wikiTitle: wikiTitle,
        photo: photo,
        guideSection: guideSection,
      );

  String name(String lang) => lang == 'ar' ? nameAr : nameEn;
  String description(String lang) => lang == 'ar' ? descriptionAr : descriptionEn;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameAr': nameAr,
        'nameEn': nameEn,
        'scientificName': scientificName,
        'category': category.name,
        'placements': placements.map((p) => p.name).toList(),
        'sun': sun.name,
        'water': water.name,
        'wateringEveryDays': wateringEveryDays,
        'toxic': toxic,
        'descriptionAr': descriptionAr,
        'descriptionEn': descriptionEn,
        'source': source,
        'guideBacked': guideBacked,
        'addedBy': addedBy,
        'wikiTitle': wikiTitle,
        'photo': photo,
        'guideSection': guideSection,
      };

  factory Plant.fromJson(Map<String, dynamic> j) => Plant(
        id: j['id'],
        nameAr: j['nameAr'],
        nameEn: j['nameEn'],
        scientificName: j['scientificName'],
        category: _enumByName(PlantCategory.values, j['category']),
        placements: (j['placements'] as List).map((p) => _enumByName(Placement.values, p as String)).toSet(),
        sun: _enumByName(Sun.values, j['sun']),
        water: _enumByName(Water.values, j['water']),
        wateringEveryDays: j['wateringEveryDays'],
        toxic: j['toxic'],
        descriptionAr: j['descriptionAr'],
        descriptionEn: j['descriptionEn'],
        source: j['source'],
        guideBacked: j['guideBacked'] ?? true,
        addedBy: j['addedBy'],
        wikiTitle: j['wikiTitle'],
        photo: j['photo'],
        guideSection: j['guideSection'],
      );
}

class AppUser {
  const AppUser({
    required this.id,
    required this.phone,
    required this.name,
    required this.city,
    required this.role,
    this.partnerId,
  });

  final String id;

  /// Saudi mobile number in local form, 05XXXXXXXX.
  final String phone;
  final String name;
  final String city;
  final Role role;

  /// The nursery or professional record this account manages, if any.
  final String? partnerId;

  AppUser copyWith({String? name, String? city}) =>
      AppUser(id: id, phone: phone, name: name ?? this.name, city: city ?? this.city, role: role, partnerId: partnerId);

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'name': name,
        'city': city,
        'role': role.name,
        'partnerId': partnerId,
      };

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'],
        phone: j['phone'],
        name: j['name'],
        city: j['city'],
        role: _enumByName(Role.values, j['role']),
        partnerId: j['partnerId'],
      );
}

class Nursery {
  const Nursery({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.city,
    required this.district,
    required this.phone,
    required this.hours,
    required this.status,
    this.rating = 0,
    this.ratingCount = 0,
    this.lat,
    this.lng,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String city;
  final String district;
  final String phone;
  final String hours;
  final PartnerStatus status;
  final double rating;
  final int ratingCount;

  /// Map location for directions (US-18), set by the admin.
  final double? lat;
  final double? lng;

  String name(String lang) => lang == 'ar' ? nameAr : nameEn;
  bool get isVerified => status == PartnerStatus.verified;

  Nursery copyWith({String? id, String? nameAr, String? nameEn, String? city, String? district, String? phone, String? hours, PartnerStatus? status, (double, double)? Function()? location}) => Nursery(
        id: id ?? this.id,
        nameAr: nameAr ?? this.nameAr,
        nameEn: nameEn ?? this.nameEn,
        city: city ?? this.city,
        district: district ?? this.district,
        phone: phone ?? this.phone,
        hours: hours ?? this.hours,
        status: status ?? this.status,
        rating: rating,
        ratingCount: ratingCount,
        lat: location != null ? location()?.$1 : lat,
        lng: location != null ? location()?.$2 : lng,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameAr': nameAr,
        'nameEn': nameEn,
        'city': city,
        'district': district,
        'phone': phone,
        'hours': hours,
        'status': status.name,
        'rating': rating,
        'ratingCount': ratingCount,
        'lat': ?lat,
        'lng': ?lng,
      };

  factory Nursery.fromJson(Map<String, dynamic> j) => Nursery(
        id: j['id'],
        nameAr: j['nameAr'],
        nameEn: j['nameEn'],
        city: j['city'],
        district: j['district'],
        phone: j['phone'],
        hours: j['hours'],
        status: _enumByName(PartnerStatus.values, j['status']),
        rating: (j['rating'] as num).toDouble(),
        ratingCount: j['ratingCount'],
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );
}

class Professional {
  const Professional({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.cities,
    required this.services,
    required this.phone,
    required this.status,
    this.rating = 0,
    this.jobsDone = 0,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final List<String> cities;
  final Set<ServiceType> services;
  final String phone;
  final PartnerStatus status;
  final double rating;
  final int jobsDone;

  String name(String lang) => lang == 'ar' ? nameAr : nameEn;

  /// After a customer rates a confirmed job [stars] (US-32): the rating is
  /// the average over all rated jobs and the job count goes up by one.
  Professional rated(int stars) => Professional(
        id: id,
        nameAr: nameAr,
        nameEn: nameEn,
        cities: cities,
        services: services,
        phone: phone,
        status: status,
        rating: (rating * jobsDone + stars) / (jobsDone + 1),
        jobsDone: jobsDone + 1,
      );

  Professional copyWith({
    String? id,
    String? nameAr,
    String? nameEn,
    List<String>? cities,
    Set<ServiceType>? services,
    String? phone,
    PartnerStatus? status,
  }) =>
      Professional(
        id: id ?? this.id,
        nameAr: nameAr ?? this.nameAr,
        nameEn: nameEn ?? this.nameEn,
        cities: cities ?? this.cities,
        services: services ?? this.services,
        phone: phone ?? this.phone,
        status: status ?? this.status,
        rating: rating,
        jobsDone: jobsDone,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameAr': nameAr,
        'nameEn': nameEn,
        'cities': cities,
        'services': services.map((s) => s.name).toList(),
        'phone': phone,
        'status': status.name,
        'rating': rating,
        'jobsDone': jobsDone,
      };

  factory Professional.fromJson(Map<String, dynamic> j) => Professional(
        id: j['id'],
        nameAr: j['nameAr'],
        nameEn: j['nameEn'],
        cities: List<String>.from(j['cities']),
        services: (j['services'] as List).map((s) => _enumByName(ServiceType.values, s as String)).toSet(),
        phone: j['phone'],
        status: _enumByName(PartnerStatus.values, j['status']),
        rating: (j['rating'] as num).toDouble(),
        jobsDone: j['jobsDone'],
      );
}

/// A plant offered by one nursery (US-06).
class Listing {
  const Listing({
    required this.id,
    required this.nurseryId,
    required this.plantId,
    required this.price,
    required this.quantity,
    this.hidden = false,
    this.photo,
  });

  final String id;
  final String nurseryId;
  final String plantId;

  /// Price in SAR.
  final double price;
  final int quantity;
  final bool hidden;

  /// The nursery's own photo of this plant, as base64 JPEG (US-06 feedback).
  final String? photo;

  bool get isAvailable => !hidden && quantity > 0;

  Listing copyWith({double? price, int? quantity, bool? hidden, String? Function()? photo}) => Listing(
        id: id,
        nurseryId: nurseryId,
        plantId: plantId,
        price: price ?? this.price,
        quantity: quantity ?? this.quantity,
        hidden: hidden ?? this.hidden,
        photo: photo != null ? photo() : this.photo,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nurseryId': nurseryId,
        'plantId': plantId,
        'price': price,
        'quantity': quantity,
        'hidden': hidden,
        'photo': photo,
      };

  factory Listing.fromJson(Map<String, dynamic> j) => Listing(
        id: j['id'],
        nurseryId: j['nurseryId'],
        plantId: j['plantId'],
        price: (j['price'] as num).toDouble(),
        quantity: j['quantity'],
        hidden: j['hidden'] ?? false,
        photo: j['photo'],
      );
}

/// Admin-set price range for a service type (TF-07; edited in US-13).
class PriceRange {
  const PriceRange({required this.service, required this.min, required this.max});

  final ServiceType service;
  final double min;
  final double max;

  Map<String, dynamic> toJson() => {'service': service.name, 'min': min, 'max': max};

  factory PriceRange.fromJson(Map<String, dynamic> j) => PriceRange(
        service: _enumByName(ServiceType.values, j['service']),
        min: (j['min'] as num).toDouble(),
        max: (j['max'] as num).toDouble(),
      );
}

/// One change the admin made to a knowledge-base field (US-14 AC-02).
class PlantEdit {
  const PlantEdit({
    required this.plantId,
    required this.field,
    required this.oldValue,
    required this.newValue,
    required this.editorId,
    required this.editorName,
    required this.at,
  });

  final String plantId;

  /// One of: placements, sun, water, wateringEveryDays, toxic.
  final String field;
  final String oldValue;
  final String newValue;
  final String editorId;
  final String editorName;
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'plantId': plantId,
        'field': field,
        'oldValue': oldValue,
        'newValue': newValue,
        'editorId': editorId,
        'editorName': editorName,
        'at': at.toIso8601String(),
      };

  factory PlantEdit.fromJson(Map<String, dynamic> j) => PlantEdit(
        plantId: j['plantId'],
        field: j['field'],
        oldValue: j['oldValue'],
        newValue: j['newValue'],
        editorId: j['editorId'],
        editorName: j['editorName'],
        at: DateTime.parse(j['at']),
      );
}

enum ReservationStatus { pending, accepted, rejected, pickedUp }

/// Why a nursery turned a reservation down (US-17 AC-02).
enum RejectReason { outOfStock, other }

/// One plant line of a reservation, with the price when it was reserved.
class ReservationItem {
  const ReservationItem({required this.listingId, required this.plantId, required this.quantity, required this.price});

  final String listingId;
  final String plantId;
  final int quantity;
  final double price;

  Map<String, dynamic> toJson() => {'listingId': listingId, 'plantId': plantId, 'quantity': quantity, 'price': price};

  factory ReservationItem.fromJson(Map<String, dynamic> j) => ReservationItem(
        listingId: j['listingId'],
        plantId: j['plantId'],
        quantity: j['quantity'],
        price: (j['price'] as num).toDouble(),
      );
}

/// A customer's request to hold plants at one nursery (US-16). A cart with
/// plants from several nurseries becomes one reservation per nursery.
class Reservation {
  const Reservation({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.nurseryId,
    required this.items,
    required this.createdAt,
    this.status = ReservationStatus.pending,
    this.acceptedAt,
    this.rejectReason,
    this.pickedUpAt,
    this.rejectedAt,
  });

  /// How long an accepted reservation is held (OD-01).
  static const holdFor = Duration(hours: 48);

  final String id;
  final String customerId;
  final String customerName;

  /// 05XXXXXXXX, so the nursery can call the customer.
  final String customerPhone;
  final String nurseryId;
  final List<ReservationItem> items;
  final DateTime createdAt;
  final ReservationStatus status;

  /// When the nursery accepted; the hold runs [holdFor] from here.
  final DateTime? acceptedAt;
  final RejectReason? rejectReason;

  /// When the nursery marked it collected (US-20).
  final DateTime? pickedUpAt;

  /// When the nursery rejected it (US-19 notice time).
  final DateTime? rejectedAt;

  DateTime? get expiresAt => acceptedAt?.add(holdFor);

  /// An accepted reservation that was not picked up in time.
  bool isExpired(DateTime now) => status == ReservationStatus.accepted && expiresAt!.isBefore(now);

  double get total => items.fold(0, (sum, i) => sum + i.price * i.quantity);
  int get plantCount => items.fold(0, (sum, i) => sum + i.quantity);

  Reservation copyWith({ReservationStatus? status, DateTime? acceptedAt, RejectReason? rejectReason, DateTime? pickedUpAt, DateTime? rejectedAt}) => Reservation(
        id: id,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        nurseryId: nurseryId,
        items: items,
        createdAt: createdAt,
        status: status ?? this.status,
        acceptedAt: acceptedAt ?? this.acceptedAt,
        rejectReason: rejectReason ?? this.rejectReason,
        pickedUpAt: pickedUpAt ?? this.pickedUpAt,
        rejectedAt: rejectedAt ?? this.rejectedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'nurseryId': nurseryId,
        'items': items.map((i) => i.toJson()).toList(),
        'createdAt': createdAt.toUtc().toIso8601String(),
        'status': status.name,
        'acceptedAt': ?acceptedAt?.toUtc().toIso8601String(),
        'rejectReason': ?rejectReason?.name,
        'pickedUpAt': ?pickedUpAt?.toUtc().toIso8601String(),
        'rejectedAt': ?rejectedAt?.toUtc().toIso8601String(),
      };

  factory Reservation.fromJson(Map<String, dynamic> j) => Reservation(
        id: j['id'],
        customerId: j['customerId'],
        customerName: j['customerName'],
        customerPhone: j['customerPhone'],
        nurseryId: j['nurseryId'],
        items: (j['items'] as List).map((e) => ReservationItem.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        createdAt: DateTime.parse(j['createdAt']),
        status: _enumByName(ReservationStatus.values, j['status']),
        acceptedAt: j['acceptedAt'] == null ? null : DateTime.parse(j['acceptedAt']),
        rejectReason: j['rejectReason'] == null ? null : _enumByName(RejectReason.values, j['rejectReason']),
        pickedUpAt: j['pickedUpAt'] == null ? null : DateTime.parse(j['pickedUpAt']),
        rejectedAt: j['rejectedAt'] == null ? null : DateTime.parse(j['rejectedAt']),
      );
}

/// How a plant came into My Garden.
enum GardenSource { pickup, manual }

/// Where a garden plant lives, in the customer's words: in the ground, a big
/// pot on the floor, a small pot, or indoors.
enum PlantHome { ground, bigPot, smallPot, indoor }

/// One plant a customer owns (US-21). Picked-up reservations add these
/// automatically (US-20); plants bought elsewhere are added by hand.
class GardenPlant {
  const GardenPlant({
    required this.id,
    required this.ownerId,
    required this.plantId,
    required this.addedAt,
    required this.source,
    this.quantity = 1,
    this.reservationId,
    this.nurseryId,
    this.lastWateredAt,
    this.removedAt,
    this.home,
    this.pace = 1.0,
    this.lastCheckedAt,
  });

  final String id;
  final String ownerId;
  final String plantId;
  final DateTime addedAt;
  final GardenSource source;

  /// Where it lives, once the customer has said; null means the app guesses.
  final PlantHome? home;

  /// The plant's own watering pace, learned from "the soil is still moist":
  /// 1 is the usual interval, above 1 stretches it.
  final double pace;

  /// When the customer last checked and found the soil still moist.
  final DateTime? lastCheckedAt;

  /// How many of this plant came together (a reservation line of 3 is one card).
  final int quantity;

  /// The picked-up reservation and its nursery, for [GardenSource.pickup].
  final String? reservationId;
  final String? nurseryId;

  /// When the customer last said they watered it; the schedule counts from
  /// here, or from [addedAt] before the first watering.
  final DateTime? lastWateredAt;

  /// A picked-up plant the customer took out of the garden. It is kept, not
  /// deleted, so the pickup does not add it again.
  final DateTime? removedAt;

  GardenPlant copyWith({DateTime? lastWateredAt, DateTime? removedAt, PlantHome? home, double? pace, DateTime? lastCheckedAt}) => GardenPlant(
        id: id,
        ownerId: ownerId,
        plantId: plantId,
        addedAt: addedAt,
        source: source,
        quantity: quantity,
        reservationId: reservationId,
        nurseryId: nurseryId,
        lastWateredAt: lastWateredAt ?? this.lastWateredAt,
        removedAt: removedAt ?? this.removedAt,
        home: home ?? this.home,
        pace: pace ?? this.pace,
        lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'plantId': plantId,
        'addedAt': addedAt.toUtc().toIso8601String(),
        'source': source.name,
        'quantity': quantity,
        'reservationId': ?reservationId,
        'nurseryId': ?nurseryId,
        'lastWateredAt': ?lastWateredAt?.toUtc().toIso8601String(),
        'removedAt': ?removedAt?.toUtc().toIso8601String(),
        'home': ?home?.name,
        if (pace != 1.0) 'pace': pace,
        'lastCheckedAt': ?lastCheckedAt?.toUtc().toIso8601String(),
      };

  factory GardenPlant.fromJson(Map<String, dynamic> j) => GardenPlant(
        id: j['id'],
        ownerId: j['ownerId'],
        plantId: j['plantId'],
        addedAt: DateTime.parse(j['addedAt']),
        source: _enumByName(GardenSource.values, j['source']),
        quantity: j['quantity'] ?? 1,
        reservationId: j['reservationId'],
        nurseryId: j['nurseryId'],
        lastWateredAt: j['lastWateredAt'] == null ? null : DateTime.parse(j['lastWateredAt']),
        removedAt: j['removedAt'] == null ? null : DateTime.parse(j['removedAt']),
        home: j['home'] == null ? null : _enumByName(PlantHome.values, j['home']),
        pace: (j['pace'] as num?)?.toDouble() ?? 1.0,
        lastCheckedAt: j['lastCheckedAt'] == null ? null : DateTime.parse(j['lastCheckedAt']),
      );
}

/// Kinds of entries in a garden plant's history (US-22).
enum HistoryKind {
  /// Added by hand (from the garden plant itself, not stored).
  added,

  /// Collected from a nursery (from the garden plant itself, not stored).
  pickedUp,
  watered,
  note,

  /// A growth photo the customer took.
  photo,

  /// An Ask Mashtal photo check result (Sprint 4).
  check,

  /// A professional's feedback after a job (Sprint 4).
  proFeedback,
}

/// One stored event in a garden plant's history (US-22).
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.ownerId,
    required this.gardenPlantId,
    required this.kind,
    required this.at,
    this.text,
    this.sourceName,
    this.photo,
    this.bookingId,
  });

  final String id;

  /// The job a [HistoryKind.proFeedback] entry came from (US-31).
  final String? bookingId;

  /// A growth photo, as base64 JPEG, for [HistoryKind.photo].
  final String? photo;

  /// The customer who owns the plant.
  final String ownerId;
  final String gardenPlantId;
  final HistoryKind kind;
  final DateTime at;

  /// The note, the likely cause, or the feedback.
  final String? text;

  /// Who it came from when not the customer, e.g. the professional's name.
  final String? sourceName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'gardenPlantId': gardenPlantId,
        'kind': kind.name,
        'at': at.toUtc().toIso8601String(),
        'text': ?text,
        'sourceName': ?sourceName,
        'photo': ?photo,
        'bookingId': ?bookingId,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'],
        ownerId: j['ownerId'],
        gardenPlantId: j['gardenPlantId'],
        kind: _enumByName(HistoryKind.values, j['kind']),
        at: DateTime.parse(j['at']),
        text: j['text'],
        sourceName: j['sourceName'],
        photo: j['photo'],
        bookingId: j['bookingId'],
      );
}

/// Where a professional request stands: sent (US-29), then accepted with a
/// price or rejected by the professional (US-30), then marked done with
/// feedback (US-31), then confirmed and rated by the customer (US-32).
enum BookingStatus { requested, accepted, rejected, done, confirmed }

/// The visit time slots a customer can pick (US-29), in local time.
enum VisitSlot {
  morning(8, 12),
  afternoon(12, 16),
  evening(16, 20);

  const VisitSlot(this.startHour, this.endHour);
  final int startHour;
  final int endHour;
}

/// A customer's request for a professional to visit one of their garden
/// plants (US-29). The professional accepts it with a price inside the
/// admin's range, or rejects it (US-30).
class Booking {
  /// US-22 AC-02: from acceptance on, the professional may read the
  /// plant's history.
  static const showsPlantHistory = {BookingStatus.accepted, BookingStatus.done, BookingStatus.confirmed};

  const Booking({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.professionalId,
    required this.service,
    required this.gardenPlantId,
    required this.plantId,
    required this.visitAt,
    required this.slot,
    required this.createdAt,
    this.status = BookingStatus.requested,
    this.price,
    this.acceptedAt,
    this.rejectedAt,
    this.doneAt,
    this.workDone,
    this.advice,
    this.confirmedAt,
    this.proRating,
    this.jobRating,
  });

  /// A done job the customer does not confirm closes this long after it was
  /// marked done, without a rating (US-32 AC-02, OD-09).
  static const confirmWithin = Duration(hours: 72);

  /// Longest feedback texts (US-31), so both fit in one history entry.
  static const maxFeedback = 130;

  /// How long the professional has to answer (OD-07).
  static const respondWithin = Duration(hours: 24);

  /// The visit must start at least this long after the request (US-29 AC-01).
  static const minLeadTime = Duration(hours: 24);

  final String id;
  final String customerId;
  final String customerName;

  /// 05XXXXXXXX, so the professional can call the customer.
  final String customerPhone;
  final String professionalId;
  final ServiceType service;

  /// The customer's garden plant the visit is for, and which plant it is.
  final String gardenPlantId;
  final String plantId;

  /// The start of the chosen slot on the chosen day.
  final DateTime visitAt;
  final VisitSlot slot;
  final DateTime createdAt;
  final BookingStatus status;

  /// The price in SAR the professional set when accepting, inside the
  /// admin's range at that moment (US-30 AC-01, OD-08). It is kept as agreed
  /// even if the range changes later (US-13 AC-02).
  final double? price;

  /// When the professional accepted or rejected (the notice times).
  final DateTime? acceptedAt;
  final DateTime? rejectedAt;

  /// US-31: when the professional marked the job done, what they did and
  /// their advice. Both go into the plant's history.
  final DateTime? doneAt;
  final String? workDone;
  final String? advice;

  /// US-32: when the customer confirmed, and their 1–5 ratings of the
  /// professional and of the job.
  final DateTime? confirmedAt;
  final int? proRating;
  final int? jobRating;

  /// A done job that was not confirmed within [confirmWithin]: closed as
  /// done without a rating (US-32 AC-02). Worked out from the clock, as
  /// there are no scheduled Cloud Functions on the free plan.
  bool isClosedUnrated(DateTime now) => status == BookingStatus.done && doneAt != null && !now.isBefore(doneAt!.add(confirmWithin));

  /// Whether the customer can still confirm and rate it (once only).
  bool canConfirm(DateTime now) => status == BookingStatus.done && !isClosedUnrated(now);

  /// The first moment the job can be marked done: the start of the visit day
  /// (US-31 AC-02).
  DateTime get doneFrom {
    final v = visitAt.toLocal();
    return DateTime(v.year, v.month, v.day);
  }

  /// An accepted job on or after its date (US-31 AC-01).
  bool canMarkDone(DateTime now) => status == BookingStatus.accepted && !now.isBefore(doneFrom);

  /// The history text: what was done, then the advice on its own line.
  String get feedbackText => [workDone ?? '', if (advice != null && advice!.isNotEmpty) advice!].join('\n');

  /// After this the request expires if it is still unanswered (OD-07).
  DateTime get respondBy => createdAt.add(respondWithin);

  /// A request the professional did not answer in time (US-29 AC-02). It is
  /// worked out from the clock, as there are no scheduled Cloud Functions on
  /// the free plan.
  bool isExpired(DateTime now) => status == BookingStatus.requested && !now.isBefore(respondBy);

  /// Whether the professional can still accept or reject it.
  bool isOpen(DateTime now) => status == BookingStatus.requested && !isExpired(now);

  Booking copyWith({
    BookingStatus? status,
    double? price,
    DateTime? acceptedAt,
    DateTime? rejectedAt,
    DateTime? doneAt,
    String? workDone,
    String? advice,
    DateTime? confirmedAt,
    int? proRating,
    int? jobRating,
  }) =>
      Booking(
        id: id,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        professionalId: professionalId,
        service: service,
        gardenPlantId: gardenPlantId,
        plantId: plantId,
        visitAt: visitAt,
        slot: slot,
        createdAt: createdAt,
        status: status ?? this.status,
        price: price ?? this.price,
        acceptedAt: acceptedAt ?? this.acceptedAt,
        rejectedAt: rejectedAt ?? this.rejectedAt,
        doneAt: doneAt ?? this.doneAt,
        workDone: workDone ?? this.workDone,
        advice: advice ?? this.advice,
        confirmedAt: confirmedAt ?? this.confirmedAt,
        proRating: proRating ?? this.proRating,
        jobRating: jobRating ?? this.jobRating,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'professionalId': professionalId,
        'service': service.name,
        'gardenPlantId': gardenPlantId,
        'plantId': plantId,
        'visitAt': visitAt.toUtc().toIso8601String(),
        'slot': slot.name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'status': status.name,
        'price': ?price,
        'acceptedAt': ?acceptedAt?.toUtc().toIso8601String(),
        'rejectedAt': ?rejectedAt?.toUtc().toIso8601String(),
        'doneAt': ?doneAt?.toUtc().toIso8601String(),
        'workDone': ?workDone,
        'advice': ?advice,
        'confirmedAt': ?confirmedAt?.toUtc().toIso8601String(),
        'proRating': ?proRating,
        'jobRating': ?jobRating,
      };

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'],
        customerId: j['customerId'],
        customerName: j['customerName'],
        customerPhone: j['customerPhone'],
        professionalId: j['professionalId'],
        service: _enumByName(ServiceType.values, j['service']),
        gardenPlantId: j['gardenPlantId'],
        plantId: j['plantId'],
        visitAt: DateTime.parse(j['visitAt']),
        slot: _enumByName(VisitSlot.values, j['slot']),
        createdAt: DateTime.parse(j['createdAt']),
        status: _enumByName(BookingStatus.values, j['status']),
        price: (j['price'] as num?)?.toDouble(),
        acceptedAt: j['acceptedAt'] == null ? null : DateTime.parse(j['acceptedAt']),
        rejectedAt: j['rejectedAt'] == null ? null : DateTime.parse(j['rejectedAt']),
        doneAt: j['doneAt'] == null ? null : DateTime.parse(j['doneAt']),
        workDone: j['workDone'],
        advice: j['advice'],
        confirmedAt: j['confirmedAt'] == null ? null : DateTime.parse(j['confirmedAt']),
        proRating: j['proRating'],
        jobRating: j['jobRating'],
      );
}
