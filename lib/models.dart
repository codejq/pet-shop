import 'dart:convert';

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
double? _dn(Object? v) => (v as num?)?.toDouble();
DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();

/// What a line on the price list or a service order is: a product sold
/// from stock (food, litter, toys, medicine), a service the shop does
/// (grooming, a vet check, a night of boarding), an animal for sale
/// (counted in stock, and registered to its new owner when sold), or
/// another charge (pet taxi, a deposit).
const itemKinds = ['product', 'service', 'animal', 'other'];

/// Animals the shop sells to, cares for and boards.
const species = [
  'dog',
  'cat',
  'bird',
  'fish',
  'rabbit',
  'hamster',
  'guinea_pig',
  'turtle',
  'reptile',
  'horse',
  'other'
];

/// An item on the price list: a product with its code, brand, stock and
/// expiry date, a service, an animal for sale with its health guarantee,
/// or another charge.
class Product {
  int? id;
  String name;

  /// The shop's own code or the product's barcode.
  String? barcode;
  String? category;

  /// product, service, animal or other.
  String kind;
  String? brand;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  /// The animal it is for or is (dog, cat, bird ...), or null for any.
  String? species;

  /// Health guarantee given with an animal, in days (0 = none).
  int guaranteeDays;

  /// Best before / expiry date of food and medicine in stock.
  DateTime? expiry;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.kind = 'product',
    this.brand,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = false,
    this.species,
    this.guaranteeDays = 0,
    this.expiry,
  });

  bool get isLow => trackStock && stock <= lowStock;
  bool get isService => kind == 'service';
  bool get isAnimal => kind == 'animal';

  /// Expires within [days] days (or has expired).
  bool expiresSoon([int days = 30, DateTime? now]) =>
      expiry != null && trackStock && stock > 0 && !expiry!.isAfter((now ?? DateTime.now()).add(Duration(days: days)));

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        kind: (m['kind'] as String?) ?? 'product',
        brand: m['brand'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 0) == 1,
        species: m['species'] as String?,
        guaranteeDays: _i(m['guarantee_days']),
        expiry: _dt(m['expiry']),
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'kind': kind,
        'brand': _s(brand),
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
        'species': _s(species),
        'guarantee_days': guaranteeDays,
        'expiry': expiry?.toIso8601String(),
      };
}

/// A customer (kind 'C', a pet owner) or a supplier ('S').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;

  /// Where to collect and return the pet (pet taxi), and printed on passports.
  String? address;

  /// Notes, e.g. "call before any extra treatment".
  String? note;

  /// Positive: the customer owes the shop (we owe a supplier). Negative:
  /// prepaid credit the customer can spend on invoices.
  double balance;

  /// Customer number, given automatically.
  String? code;

  /// Commercial registration and VAT numbers, for a business customer
  /// (a breeder, a kennel club, a hotel).
  String? crNo;
  String? vatNo;

  /// Who to deal with at a business.
  String? contact;

  /// A standing discount on every invoice, in percent (0 = none).
  double discountPct;

  /// The owner's ID or iqama number, printed on passports and ownership
  /// certificates.
  String? idNo;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.code,
    this.crNo,
    this.vatNo,
    this.contact,
    this.discountPct = 0,
    this.idNo,
  });

  bool get isClient => kind == 'C';
  bool get isBusiness => (crNo ?? '').isNotEmpty || (vatNo ?? '').isNotEmpty;

  /// Prepaid money the customer can spend on invoices.
  double get credit => balance < 0 ? -balance : 0;

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        code: m['code'] as String?,
        crNo: m['cr_no'] as String?,
        vatNo: m['vat_no'] as String?,
        contact: m['contact'] as String?,
        discountPct: _d(m['discount_pct']),
        idNo: m['id_no'] as String?,
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'code': _s(code),
        'cr_no': _s(crNo),
        'vat_no': _s(vatNo),
        'contact': _s(contact),
        'discount_pct': discountPct,
        'id_no': _s(idNo),
      };
}

/// A pet: who it is, how to identify it (microchip, tag, tattoo, photo),
/// its passport and pedigree numbers, its health notes, and its owner.
class Pet {
  int? id;
  int? partyId;
  String? partyName;
  String? partyPhone;

  String name;

  /// dog, cat, bird ... (see [species]).
  String species;
  String? breed;

  /// male or female.
  String? sex;
  bool neutered;
  DateTime? birthDate;
  String? color;

  /// Marks that tell it apart: "white star on chest".
  String? markings;

  /// Last weight, in kg.
  double weight;

  /// ISO 11784/11785 microchip number (15 digits), when and where it was implanted.
  String? microchip;
  DateTime? chipDate;
  String? chipSite;

  /// Collar tag or ring number (birds), and tattoo.
  String? tagNo;
  String? tattoo;

  /// The pet passport number (issued by the shop or an authority), and the
  /// pedigree or club registration number.
  String? passportNo;
  String? registrationNo;

  /// A small JPEG photo, base64 ('' or null = none).
  String? photo;

  /// Shown in red wherever the pet appears.
  String? allergies;

  /// Chronic conditions and regular medicines.
  String? conditions;
  String? diet;

  /// Temperament: "nervous with dryers", "bites when nails are cut".
  String? behavior;

  /// The pet's own vet, if not this shop.
  String? vetName;
  String? vetPhone;

  /// Pet insurance company and policy.
  String? insurance;

  /// active, deceased, lost or transferred (to a new owner outside the shop).
  String status;

  /// When the next grooming or visit is due.
  DateTime? nextDate;
  String? note;

  Pet({
    this.id,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.name,
    this.species = 'dog',
    this.breed,
    this.sex,
    this.neutered = false,
    this.birthDate,
    this.color,
    this.markings,
    this.weight = 0,
    this.microchip,
    this.chipDate,
    this.chipSite,
    this.tagNo,
    this.tattoo,
    this.passportNo,
    this.registrationNo,
    this.photo,
    this.allergies,
    this.conditions,
    this.diet,
    this.behavior,
    this.vetName,
    this.vetPhone,
    this.insurance,
    this.status = 'active',
    this.nextDate,
    this.note,
  });

  static const sexes = ['male', 'female'];
  static const statuses = ['active', 'deceased', 'lost', 'transferred'];

  bool get hasAllergies => (allergies ?? '').trim().isNotEmpty;
  bool get hasPhoto => (photo ?? '').isNotEmpty;

  /// "Golden Retriever", or the species when the breed isn't known.
  String breedOr(String Function(String) t) => (breed ?? '').isNotEmpty ? breed! : t('sp_$species');

  /// Grooming or a visit is due by [now].
  bool due([DateTime? now]) => nextDate != null && !nextDate!.isAfter(now ?? DateTime.now());

  /// Microchips are compared by their digits only.
  static String chipKey(String c) => c.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();

  factory Pet.fromMap(Map<String, Object?> m) => Pet(
        id: m['id'] as int?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        name: (m['name'] as String?) ?? '',
        species: (m['species'] as String?) ?? 'other',
        breed: m['breed'] as String?,
        sex: m['sex'] as String?,
        neutered: (m['neutered'] as int? ?? 0) == 1,
        birthDate: _dt(m['birth_date']),
        color: m['color'] as String?,
        markings: m['markings'] as String?,
        weight: _d(m['weight']),
        microchip: m['microchip'] as String?,
        chipDate: _dt(m['chip_date']),
        chipSite: m['chip_site'] as String?,
        tagNo: m['tag_no'] as String?,
        tattoo: m['tattoo'] as String?,
        passportNo: m['passport_no'] as String?,
        registrationNo: m['registration_no'] as String?,
        photo: m['photo'] as String?,
        allergies: m['allergies'] as String?,
        conditions: m['conditions'] as String?,
        diet: m['diet'] as String?,
        behavior: m['behavior'] as String?,
        vetName: m['vet_name'] as String?,
        vetPhone: m['vet_phone'] as String?,
        insurance: m['insurance'] as String?,
        status: (m['status'] as String?) ?? 'active',
        nextDate: _dt(m['next_date']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'party_id': partyId,
        'name': name.trim(),
        'species': species,
        'breed': _s(breed),
        'sex': sex,
        'neutered': neutered ? 1 : 0,
        'birth_date': birthDate?.toIso8601String(),
        'color': _s(color),
        'markings': _s(markings),
        'weight': weight,
        'microchip': _s(microchip),
        'chip_key': (microchip ?? '').trim().isEmpty ? null : chipKey(microchip!),
        'chip_date': chipDate?.toIso8601String(),
        'chip_site': _s(chipSite),
        'tag_no': _s(tagNo),
        'tattoo': _s(tattoo),
        'passport_no': _s(passportNo),
        'registration_no': _s(registrationNo),
        'photo': (photo ?? '').isEmpty ? null : photo,
        'allergies': _s(allergies),
        'conditions': _s(conditions),
        'diet': _s(diet),
        'behavior': _s(behavior),
        'vet_name': _s(vetName),
        'vet_phone': _s(vetPhone),
        'insurance': _s(insurance),
        'status': status,
        'next_date': nextDate?.toIso8601String(),
        'note': _s(note),
      };
}

/// A vaccine, deworming or flea and tick treatment given to a pet, and
/// when the next one is due. Printed in the passport.
class Vaccination {
  int? id;
  int petId;
  String? petName;
  String? petSpecies;
  int? partyId;
  String? partyName;
  String? partyPhone;

  /// vaccine, deworm, flea or other.
  String kind;

  /// "Rabies", "DHPPi", "Tricat" ...
  String name;
  String? batch;
  String? maker;
  DateTime given;
  DateTime? nextDue;

  /// The vet who gave it (name, licence).
  String? vet;
  int? jobId;
  String? note;

  /// The owner was reminded of the next one.
  bool reminded;

  Vaccination({
    this.id,
    required this.petId,
    this.petName,
    this.petSpecies,
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.kind = 'vaccine',
    required this.name,
    this.batch,
    this.maker,
    required this.given,
    this.nextDue,
    this.vet,
    this.jobId,
    this.note,
    this.reminded = false,
  });

  static const kinds = ['vaccine', 'deworm', 'flea', 'other'];

  bool due([DateTime? now, int days = 0]) =>
      nextDue != null && !nextDue!.isAfter((now ?? DateTime.now()).add(Duration(days: days)));

  factory Vaccination.fromMap(Map<String, Object?> m) => Vaccination(
        id: m['id'] as int?,
        petId: (m['pet_id'] as int?) ?? 0,
        petName: m['pet_name'] as String?,
        petSpecies: m['pet_species'] as String?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        kind: (m['kind'] as String?) ?? 'vaccine',
        name: (m['name'] as String?) ?? '',
        batch: m['batch'] as String?,
        maker: m['maker'] as String?,
        given: _dt(m['given']) ?? DateTime.now(),
        nextDue: _dt(m['next_due']),
        vet: m['vet'] as String?,
        jobId: m['job_id'] as int?,
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'pet_id': petId,
        'kind': kind,
        'name': name.trim(),
        'batch': _s(batch),
        'maker': _s(maker),
        'given': given.toIso8601String(),
        'next_due': nextDue?.toIso8601String(),
        'vet': _s(vet),
        'job_id': jobId,
        'note': _s(note),
        'reminded': reminded ? 1 : 0,
      };
}

/// A kennel, cattery suite, cage or aquarium where boarding pets stay.
class Kennel {
  int? id;
  String name;

  /// dog, cat, small (rabbits, hamsters), bird or other.
  String kind;

  /// S, M, L or XL.
  String size;

  /// Price of one night.
  double rate;
  String? note;
  bool active;

  Kennel(
      {this.id, required this.name, this.kind = 'dog', this.size = 'M', this.rate = 0, this.note, this.active = true});

  static const kinds = ['dog', 'cat', 'small', 'bird', 'other'];
  static const sizes = ['S', 'M', 'L', 'XL'];

  factory Kennel.fromMap(Map<String, Object?> m) => Kennel(
        id: m['id'] as int?,
        name: (m['name'] as String?) ?? '',
        kind: (m['kind'] as String?) ?? 'dog',
        size: (m['size'] as String?) ?? 'M',
        rate: _d(m['rate']),
        note: m['note'] as String?,
        active: (m['active'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() =>
      {'name': name.trim(), 'kind': kind, 'size': size, 'rate': rate, 'note': _s(note), 'active': active ? 1 : 0};
}

/// A boarding stay (pet hotel): the pet, its kennel, the dates, how to
/// feed it and give its medicines, what it came with, and the daily log.
class Stay {
  int? id;
  int? partyId;
  String? partyName;
  String? partyPhone;
  int? petId;
  String? petName;
  String? petSpecies;
  String? petPhoto;
  String? petAllergies;
  int? kennelId;
  String? kennelName;

  DateTime checkIn;

  /// When the owner said they would collect the pet, and when they did.
  DateTime checkOutPlan;
  DateTime? checkOut;

  /// Price of a night for this stay (from the kennel, can be changed).
  double rate;

  /// booked, in (staying now), out (gone home) or cancelled.
  String status;
  String? feeding;
  String? medication;

  /// Lead, bed, toys, food brought from home.
  String? belongings;
  String? emergencyName;
  String? emergencyPhone;

  /// Vaccinations were checked up to date at check-in.
  bool vaccinesOk;

  /// Paid in advance, deducted on the invoice.
  double deposit;
  int? saleId;
  int? staffId;
  String? note;

  Stay({
    this.id,
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.petId,
    this.petName,
    this.petSpecies,
    this.petPhoto,
    this.petAllergies,
    this.kennelId,
    this.kennelName,
    required this.checkIn,
    required this.checkOutPlan,
    this.checkOut,
    this.rate = 0,
    this.status = 'booked',
    this.feeding,
    this.medication,
    this.belongings,
    this.emergencyName,
    this.emergencyPhone,
    this.vaccinesOk = false,
    this.deposit = 0,
    this.saleId,
    this.staffId,
    this.note,
  });

  static const statuses = ['booked', 'in', 'out', 'cancelled'];

  bool get staying => status == 'in';
  bool get open => status == 'booked' || status == 'in';

  /// Nights charged: from check-in to check-out (or the planned day), at
  /// least one. A day counts from the calendar date, so a pet that comes
  /// on the 1st and leaves on the 3rd stays two nights.
  int nights([DateTime? at]) {
    final a = DateTime(checkIn.year, checkIn.month, checkIn.day);
    final e = at ?? checkOut ?? checkOutPlan;
    final b = DateTime(e.year, e.month, e.day);
    final n = b.difference(a).inHours / 24;
    return n.round() < 1 ? 1 : n.round();
  }

  double total([DateTime? at]) => nights(at) * rate;

  /// Still here after the planned day.
  bool overdue([DateTime? now]) {
    final n = now ?? DateTime.now();
    final plan = DateTime(checkOutPlan.year, checkOutPlan.month, checkOutPlan.day + 1);
    return staying && n.isAfter(plan);
  }

  factory Stay.fromMap(Map<String, Object?> m) => Stay(
        id: m['id'] as int?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        petId: m['pet_id'] as int?,
        petName: m['pet_name'] as String?,
        petSpecies: m['pet_species'] as String?,
        petPhoto: m['pet_photo'] as String?,
        petAllergies: m['pet_allergies'] as String?,
        kennelId: m['kennel_id'] as int?,
        kennelName: m['kennel_name'] as String?,
        checkIn: _dt(m['check_in']) ?? DateTime.now(),
        checkOutPlan: _dt(m['check_out_plan']) ?? DateTime.now(),
        checkOut: _dt(m['check_out']),
        rate: _d(m['rate']),
        status: (m['status'] as String?) ?? 'booked',
        feeding: m['feeding'] as String?,
        medication: m['medication'] as String?,
        belongings: m['belongings'] as String?,
        emergencyName: m['emergency_name'] as String?,
        emergencyPhone: m['emergency_phone'] as String?,
        vaccinesOk: (m['vaccines_ok'] as int? ?? 0) == 1,
        deposit: _d(m['deposit']),
        saleId: m['sale_id'] as int?,
        staffId: m['staff_id'] as int?,
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'party_id': partyId,
        'pet_id': petId,
        'kennel_id': kennelId,
        'check_in': checkIn.toIso8601String(),
        'check_out_plan': checkOutPlan.toIso8601String(),
        'check_out': checkOut?.toIso8601String(),
        'rate': rate,
        'status': status,
        'feeding': _s(feeding),
        'medication': _s(medication),
        'belongings': _s(belongings),
        'emergency_name': _s(emergencyName),
        'emergency_phone': _s(emergencyPhone),
        'vaccines_ok': vaccinesOk ? 1 : 0,
        'deposit': deposit,
        'sale_id': saleId,
        'staff_id': staffId,
        'note': _s(note),
      };
}

/// One entry in a boarding pet's daily log: fed, walked, medicine given ...
class StayLog {
  int? id;
  int stayId;
  DateTime at;

  /// fed, walk, meds, play, potty, groom, vet or note.
  String kind;
  String? note;
  int? staffId;
  String? staffName;

  StayLog(
      {this.id, required this.stayId, required this.at, this.kind = 'note', this.note, this.staffId, this.staffName});

  static const kinds = ['fed', 'walk', 'meds', 'play', 'potty', 'groom', 'vet', 'note'];

  factory StayLog.fromMap(Map<String, Object?> m) => StayLog(
        id: m['id'] as int?,
        stayId: (m['stay_id'] as int?) ?? 0,
        at: _dt(m['at']) ?? DateTime.now(),
        kind: (m['kind'] as String?) ?? 'note',
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
      );

  Map<String, Object?> toMap() =>
      {'stay_id': stayId, 'at': at.toIso8601String(), 'kind': kind, 'note': _s(note), 'staff_id': staffId};
}

/// A certificate the shop issues for a pet: health, fit to travel,
/// vaccination record, microchip implantation, ownership (sale or
/// transfer), adoption, boarding or grooming. Printed on A4 with a QR code.
class Certificate {
  int? id;

  /// The printed number, e.g. HC-2026-00012.
  String no;

  /// health, travel, vaccination, microchip, ownership, adoption, boarding or training.
  String kind;
  int petId;
  String? petName;
  int? partyId;
  String? partyName;
  DateTime issued;
  DateTime? validUntil;

  /// Who signs it: the vet or the manager, with their licence number.
  String? issuer;

  /// Travel: the country and city the pet is going to.
  String? destination;

  /// Health: what the examination found ("clinically healthy, free of
  /// external parasites, fit to travel").
  String? findings;

  /// Ownership: the new owner (a customer).
  int? newOwnerId;
  String? newOwnerName;
  String? note;
  bool voided;

  Certificate({
    this.id,
    this.no = '',
    this.kind = 'health',
    required this.petId,
    this.petName,
    this.partyId,
    this.partyName,
    required this.issued,
    this.validUntil,
    this.issuer,
    this.destination,
    this.findings,
    this.newOwnerId,
    this.newOwnerName,
    this.note,
    this.voided = false,
  });

  static const kinds = [
    'health',
    'travel',
    'vaccination',
    'microchip',
    'ownership',
    'adoption',
    'boarding',
    'training'
  ];

  /// Number prefixes by kind.
  static const prefixes = {
    'health': 'HC',
    'travel': 'TC',
    'vaccination': 'VC',
    'microchip': 'MC',
    'ownership': 'OC',
    'adoption': 'AD',
    'boarding': 'BC',
    'training': 'TR',
  };

  /// Days a certificate is valid by default (0 = no end date).
  static const validDays = {'health': 30, 'travel': 10};

  bool get expired => validUntil != null && validUntil!.isBefore(DateTime.now());

  factory Certificate.fromMap(Map<String, Object?> m) => Certificate(
        id: m['id'] as int?,
        no: (m['no'] as String?) ?? '',
        kind: (m['kind'] as String?) ?? 'health',
        petId: (m['pet_id'] as int?) ?? 0,
        petName: m['pet_name'] as String?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        issued: _dt(m['issued']) ?? DateTime.now(),
        validUntil: _dt(m['valid_until']),
        issuer: m['issuer'] as String?,
        destination: m['destination'] as String?,
        findings: m['findings'] as String?,
        newOwnerId: m['new_owner_id'] as int?,
        newOwnerName: m['new_owner_name'] as String?,
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'no': no,
        'kind': kind,
        'pet_id': petId,
        'party_id': partyId,
        'issued': issued.toIso8601String(),
        'valid_until': validUntil?.toIso8601String(),
        'issuer': _s(issuer),
        'destination': _s(destination),
        'findings': _s(findings),
        'new_owner_id': newOwnerId,
        'note': _s(note),
        'voided': voided ? 1 : 0,
      };
}

/// A message sent to a customer (WhatsApp, SMS or email), kept on their file.
class MessageLog {
  int? id;
  DateTime at;
  int? partyId;
  String? partyName;
  int? petId;

  /// whatsapp, sms or email.
  String channel;

  /// What it was about: vaccine, appointment, grooming, boarding, birthday, ready, invoice, other.
  String topic;
  String to;
  String text;

  MessageLog({
    this.id,
    required this.at,
    this.partyId,
    this.partyName,
    this.petId,
    required this.channel,
    this.topic = 'other',
    required this.to,
    required this.text,
  });

  static const channels = ['whatsapp', 'sms', 'email'];

  factory MessageLog.fromMap(Map<String, Object?> m) => MessageLog(
        id: m['id'] as int?,
        at: _dt(m['at']) ?? DateTime.now(),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        petId: m['pet_id'] as int?,
        channel: (m['channel'] as String?) ?? 'whatsapp',
        topic: (m['topic'] as String?) ?? 'other',
        to: (m['to_addr'] as String?) ?? '',
        text: (m['text'] as String?) ?? '',
      );

  Map<String, Object?> toMap() => {
        'at': at.toIso8601String(),
        'party_id': partyId,
        'pet_id': petId,
        'channel': channel,
        'topic': topic,
        'to_addr': to,
        'text': text,
      };
}

/// One line of an invoice: a product, a service, an animal or another charge.
class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// product, service, animal or other; null for a line typed in.
  String? kind;

  /// The code, or a note such as "for Max".
  String? note;

  /// Who did the work (optional), the staff member's commission rate at the
  /// time of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  /// Health guarantee on an animal sold, in days (0 = none).
  int guaranteeDays;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.kind,
    this.note,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
    this.guaranteeDays = 0,
  });

  double get total => qty * price;
  bool get isAnimal => kind == 'animal';

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        kind: m['kind'] as String?,
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
        guaranteeDays: _i(m['guarantee_days']),
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'kind': kind,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'guarantee_days': guaranteeDays,
      };
}

/// An invoice: the bill for a service order or a boarding stay, or a
/// counter sale. Once saved it is not changed (a Saudi Phase 2 invoice is
/// signed); it is cancelled with a credit note instead.
class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;

  /// cash, card, transfer, credit (pay later) or wallet (prepaid credit).
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The staff member who made the invoice.
  int? staffId;
  String? staffName;

  /// The service order or boarding stay it bills, and the pet.
  int? jobId;
  int? stayId;
  int? petId;
  String? petName;
  String? petSpecies;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.jobId,
    this.stayId,
    this.petId,
    this.petName,
    this.petSpecies,
  });

  /// What the customer still owes on this invoice.
  double get due => total - paid;

  /// The invoice number as printed.
  String get ticket => ticketOf(id);

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        jobId: m['job_id'] as int?,
        stayId: m['stay_id'] as int?,
        petId: m['pet_id'] as int?,
        petName: m['pet_name'] as String?,
        petSpecies: m['pet_species'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'job_id': jobId,
        'stay_id': stayId,
        'pet_id': petId,
      };
}

/// A service order or invoice number as printed: five digits, e.g. 00042.
String ticketOf(int? id) => '${id ?? 0}'.padLeft(5, '0');

/// What a service order is for.
const jobKinds = ['grooming', 'vet', 'daycare', 'training', 'other'];

/// The health check done when a pet comes in, in the usual order.
const inspectionPoints = [
  'coat',
  'skin',
  'fleas',
  'ticks',
  'eyes',
  'ears',
  'nose',
  'teeth',
  'nails',
  'paws',
  'weight',
  'hydration',
  'mobility',
  'behavior',
];

/// How a point was found: ok (normal), soon (watch it) or now (a problem to deal with).
const inspectionStates = ['ok', 'soon', 'now'];

/// One medicine prescribed on a vet visit.
class Med {
  String drug;
  String? dose;
  String? frequency;
  String? duration;

  /// oral, topical, injection, eye drops, ear drops ...
  String? route;
  String? note;

  Med({required this.drug, this.dose, this.frequency, this.duration, this.route, this.note});

  static const routes = ['oral', 'topical', 'injection', 'eye', 'ear', 'other'];

  String line(String Function(String) t) => [
        drug,
        if ((dose ?? '').isNotEmpty) dose!,
        if ((frequency ?? '').isNotEmpty) frequency!,
        if ((duration ?? '').isNotEmpty) duration!,
        if ((route ?? '').isNotEmpty) t('route_$route'),
      ].join(' · ');

  factory Med.fromMap(Map<String, Object?> m) => Med(
        drug: (m['drug'] as String?) ?? '',
        dose: m['dose'] as String?,
        frequency: m['frequency'] as String?,
        duration: m['duration'] as String?,
        route: m['route'] as String?,
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'drug': drug.trim(),
        'dose': _s(dose),
        'frequency': _s(frequency),
        'duration': _s(duration),
        'route': route,
        'note': _s(note),
      };
}

/// One line of a service order: a service, a product or another charge,
/// with the staff member who did it and whether the owner approved it.
class JobItem {
  int? id;
  int? productId;
  String name;

  /// product, service, animal or other.
  String kind;
  double qty;
  double price;
  double cost;
  String? note;
  int? staffId;
  String? staffName;
  double commissionPct;

  /// Approved by the owner: only approved lines are done and invoiced.
  bool approved;

  JobItem({
    this.id,
    this.productId,
    required this.name,
    this.kind = 'service',
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
    this.note,
    this.staffId,
    this.staffName,
    this.commissionPct = 0,
    this.approved = true,
  });

  double get total => qty * price;

  /// A copy, e.g. to edit without changing the original until saved.
  JobItem copy() => JobItem.fromMap({...toMap(), 'id': id, 'staff_name': staffName});

  SaleItem toSaleItem() => SaleItem(
        productId: productId,
        name: name,
        qty: qty,
        price: price,
        cost: cost,
        kind: kind,
        note: note,
        staffId: staffId,
        commissionPct: commissionPct,
        staffName: staffName,
      );

  factory JobItem.fromMap(Map<String, Object?> m) => JobItem(
        id: m['id'] as int?,
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'service',
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        commissionPct: _d(m['commission_pct']),
        approved: (m['approved'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'kind': kind,
        'qty': qty,
        'price': price,
        'cost': cost,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'approved': approved ? 1 : 0,
      };
}

/// A service order: a pet in the shop for grooming, a vet visit, daycare or
/// training, from check-in and the health check, through the owner's
/// approval of the estimate and the care itself, to the invoice and the
/// pick-up.
class Job {
  int? id;
  DateTime date;

  /// grooming, vet, daycare, training or other.
  String kind;
  int? partyId;
  String? partyName;
  String? partyPhone;
  int? petId;
  String? petName;
  String? petSpecies;
  String? petBreed;
  String? petAllergies;

  /// Weight at check-in, in kg.
  double weight;

  /// Vet visits: temperature (°C), heart rate and breathing (per minute).
  double? temp;
  int? heart;
  int? resp;

  /// What the owner asks for or says is wrong, and what the shop found.
  String? complaint;
  String? diagnosis;

  /// Treatment given (vet), or the style and products used (grooming).
  String? treatment;

  /// Health check at check-in: point -> ok / soon / now.
  Map<String, String> inspection;

  /// What came with the pet (lead, collar, carrier) and coat notes.
  String? bodyNotes;

  /// received, diagnosis, approval, repair, parts, ready or delivered:
  /// shown as checked in, assessment, owner's approval, in care, waiting,
  /// ready for pick-up and collected.
  String status;

  /// The grooming table, room or run the pet is in, e.g. "Table 2".
  String? bay;

  /// Who opened the order, and the groomer, vet or trainer doing the work.
  int? staffId;
  String? staffName;
  int? handlerId;
  String? handlerName;

  DateTime? promisedAt;
  DateTime? approvedAt;
  DateTime? readyAt;
  DateTime? deliveredAt;

  /// Done first.
  bool urgent;

  /// A free re-check (follow-up) of an earlier order: billed at no charge.
  int? followUpOf;

  /// The invoice made from it.
  int? saleId;
  bool voided;
  String? note;

  /// When the next grooming or re-check is due, set at pick-up.
  DateTime? nextDate;

  List<JobItem> items;

  /// Medicines prescribed on a vet visit.
  List<Med> meds;

  Job({
    this.id,
    required this.date,
    this.kind = 'grooming',
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.petId,
    this.petName,
    this.petSpecies,
    this.petBreed,
    this.petAllergies,
    this.weight = 0,
    this.temp,
    this.heart,
    this.resp,
    this.complaint,
    this.diagnosis,
    this.treatment,
    Map<String, String>? inspection,
    this.bodyNotes,
    this.status = 'received',
    this.bay,
    this.staffId,
    this.staffName,
    this.handlerId,
    this.handlerName,
    this.promisedAt,
    this.approvedAt,
    this.readyAt,
    this.deliveredAt,
    this.urgent = false,
    this.followUpOf,
    this.saleId,
    this.voided = false,
    this.note,
    this.nextDate,
    List<JobItem>? items,
    List<Med>? meds,
  })  : inspection = inspection ?? {},
        items = items ?? [],
        meds = meds ?? [];

  /// The steps of an order, in order. "parts" (waiting: for the owner, a
  /// test result, or a medicine) sits beside "repair" (in care) and is not
  /// a step of its own on the progress bar.
  static const statuses = ['received', 'diagnosis', 'approval', 'repair', 'parts', 'ready', 'delivered'];

  /// The steps shown on the progress bar.
  static const steps = ['received', 'diagnosis', 'approval', 'repair', 'ready', 'delivered'];

  /// In the shop.
  bool get open => !voided && status != 'delivered';

  /// Still being cared for (not ready yet).
  bool get inWork => open && status != 'ready';

  bool isLate([DateTime? now]) => inWork && promisedAt != null && promisedAt!.isBefore(now ?? DateTime.now());

  bool get invoiced => saleId != null;
  bool get followUp => followUpOf != null;
  bool get isVet => kind == 'vet';

  /// Lines the owner approved: done and billed.
  List<JobItem> get approvedItems => [
        for (final i in items)
          if (i.approved) i
      ];

  /// The estimate: every line, approved or not.
  double get estimate => items.fold(0.0, (a, i) => a + i.total);

  /// What is billed: approved lines only.
  double get approvedTotal => approvedItems.fold(0.0, (a, i) => a + i.total);

  double get servicesTotal => approvedItems.where((i) => i.kind == 'service').fold(0.0, (a, i) => a + i.total);
  double get productsTotal => approvedItems.where((i) => i.kind != 'service').fold(0.0, (a, i) => a + i.total);

  /// Lines still waiting for the owner's yes.
  bool get hasDeclined => items.any((i) => !i.approved);

  /// Points found needing attention now or soon.
  List<String> get findings => [
        for (final p in inspectionPoints)
          if ((inspection[p] ?? 'ok') != 'ok') p
      ];

  /// The next step on the board, or null when there is none.
  String? get nextStatus => switch (open ? status : '') {
        'received' => 'diagnosis',
        'diagnosis' => 'approval',
        'approval' => 'repair',
        'parts' => 'repair',
        'repair' => 'ready',
        'ready' => 'delivered',
        _ => null,
      };

  String get ticket => ticketOf(id);

  static Map<String, String> decodeInspection(String? s) {
    if (s == null || s.isEmpty) return {};
    try {
      return (jsonDecode(s) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  static List<Med> decodeMeds(String? s) {
    if (s == null || s.isEmpty) return [];
    try {
      return [for (final m in jsonDecode(s) as List) Med.fromMap((m as Map).cast<String, Object?>())];
    } catch (_) {
      return [];
    }
  }

  factory Job.fromMap(Map<String, Object?> m, [List<JobItem>? items]) => Job(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        kind: (m['kind'] as String?) ?? 'grooming',
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        petId: m['pet_id'] as int?,
        petName: m['pet_name'] as String?,
        petSpecies: m['pet_species'] as String?,
        petBreed: m['pet_breed'] as String?,
        petAllergies: m['pet_allergies'] as String?,
        weight: _d(m['weight']),
        temp: _dn(m['temp']),
        heart: (m['heart'] as num?)?.toInt(),
        resp: (m['resp'] as num?)?.toInt(),
        complaint: m['complaint'] as String?,
        diagnosis: m['diagnosis'] as String?,
        treatment: m['treatment'] as String?,
        inspection: decodeInspection(m['inspection'] as String?),
        bodyNotes: m['body_notes'] as String?,
        status: (m['status'] as String?) ?? 'received',
        bay: m['bay'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        handlerId: m['handler_id'] as int?,
        handlerName: m['handler_name'] as String?,
        promisedAt: _dt(m['promised_at']),
        approvedAt: _dt(m['approved_at']),
        readyAt: _dt(m['ready_at']),
        deliveredAt: _dt(m['delivered_at']),
        urgent: (m['urgent'] as int? ?? 0) == 1,
        followUpOf: m['follow_up_of'] as int?,
        saleId: m['sale_id'] as int?,
        voided: (m['voided'] as int? ?? 0) == 1,
        note: m['note'] as String?,
        nextDate: _dt(m['next_date']),
        items: items,
        meds: decodeMeds(m['meds'] as String?),
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'kind': kind,
        'party_id': partyId,
        'pet_id': petId,
        'weight': weight,
        'temp': temp,
        'heart': heart,
        'resp': resp,
        'complaint': _s(complaint),
        'diagnosis': _s(diagnosis),
        'treatment': _s(treatment),
        'inspection': inspection.isEmpty ? null : jsonEncode(inspection),
        'body_notes': _s(bodyNotes),
        'status': status,
        'bay': _s(bay),
        'staff_id': staffId,
        'handler_id': handlerId,
        'promised_at': promisedAt?.toIso8601String(),
        'approved_at': approvedAt?.toIso8601String(),
        'ready_at': readyAt?.toIso8601String(),
        'delivered_at': deliveredAt?.toIso8601String(),
        'urgent': urgent ? 1 : 0,
        'follow_up_of': followUpOf,
        'sale_id': saleId,
        'voided': voided ? 1 : 0,
        'note': _s(note),
        'next_date': nextDate?.toIso8601String(),
        'meds': meds.isEmpty ? null : jsonEncode([for (final m in meds) m.toMap()]),
      };
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost});

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?, name: m['name'] as String, qty: _d(m['qty']), cost: _d(m['cost']));

  Map<String, Object?> toMap() => {'product_id': productId, 'name': name, 'qty': qty, 'cost': cost};
}

/// A bill from a supplier: food, litter, accessories, medicines, animals.
class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
      };
}

/// A running cost: rent, electricity, salaries, grooming tools, cleaning.
class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;

  Expense({this.id, required this.date, this.category, required this.amount, this.note});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
      };
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// A member of the shop's staff: who receives pets, grooms, treats, looks
/// after boarders, trains, sells or drives. Staff may earn a commission on
/// the lines they do.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// manager, reception, groomer, vet, vet_tech, keeper, trainer, cashier, driver or other.
  String role;

  /// Monthly salary, shown in the staff report.
  double salary;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  /// A vet's licence number, printed on certificates and prescriptions.
  String? licence;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'groomer',
    this.salary = 0,
    List<int>? days,
    this.from = '08:00',
    this.to = '20:00',
    this.licence,
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isDriver => role == 'driver';

  /// Cares for pets: a groomer, a vet, a vet technician, a kennel keeper or a trainer.
  bool get isHandler => const ['groomer', 'vet', 'vet_tech', 'keeper', 'trainer'].contains(role);

  /// Signs vet certificates and prescriptions.
  bool get isVet => role == 'vet';

  static const roles = [
    'manager',
    'reception',
    'groomer',
    'vet',
    'vet_tech',
    'keeper',
    'trainer',
    'cashier',
    'driver',
    'other'
  ];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'groomer',
        salary: _d(m['salary']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '08:00',
        to: m['hours_to'] as String? ?? '20:00',
        licence: m['licence'] as String?,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'salary': salary,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
        'licence': _s(licence),
      };
}

/// A booking: a pet booked in for grooming, a vet visit, boarding, daycare
/// or training at a time, or a pet collected from or taken home to the
/// owner's address by the pet taxi.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;

  /// Where to collect or return the pet.
  String? address;
  int? staffId;
  String? staffName;

  /// The pet, and the service order opened from it (or returned with it).
  int? petId;
  String? petName;
  int? jobId;

  /// booked, confirmed, done, cancelled or no_show.
  String status;

  /// What the pet is booked for, e.g. "full groom and nail trim".
  String? note;
  bool reminded;

  /// grooming, vet, boarding, daycare, training (the owner brings the
  /// pet), pickup or delivery (pet taxi).
  String kind;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 60,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.staffId,
    this.staffName,
    this.petId,
    this.petName,
    this.jobId,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.kind = 'grooming',
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to happen.
  bool get open => status == 'booked' || status == 'confirmed';

  /// The pet taxi goes out for it.
  bool get trip => kind == 'pickup' || kind == 'delivery';

  static const statuses = ['booked', 'confirmed', 'done', 'cancelled', 'no_show'];
  static const kinds = ['grooming', 'vet', 'boarding', 'daycare', 'training', 'pickup', 'delivery'];

  /// The service order kind a booking opens.
  String get jobKind => jobKinds.contains(kind) ? kind : 'grooming';

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 60,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        petId: m['pet_id'] as int?,
        petName: m['pet_name'] as String?,
        jobId: m['job_id'] as int?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        kind: m['kind'] as String? ?? 'grooming',
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'address': _s(address),
        'staff_id': staffId,
        'pet_id': petId,
        'job_id': jobId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'kind': kind,
      };
}

/// One staff member's work in a period: lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// The counts on the board and the home screen.
class BoardCounts {
  final int received, approval, repair, ready, late, bookingsToday;
  final double revenueToday;

  /// Pets boarding now, and arriving and going home today.
  final int boarding, arrivals, departures;

  /// Vaccines and treatments due within a week (or overdue).
  final int vaccinesDue;

  const BoardCounts(
      this.received, this.approval, this.repair, this.ready, this.late, this.bookingsToday, this.revenueToday,
      {this.boarding = 0, this.arrivals = 0, this.departures = 0, this.vaccinesDue = 0});

  /// Pets in the shop on service orders.
  int get inShop => received + approval + repair + ready;
}
