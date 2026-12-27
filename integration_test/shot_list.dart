import 'package:flutter/widgets.dart';
import 'package:pet_shop_manager/screens/appointments.dart';
import 'package:pet_shop_manager/screens/boarding.dart';
import 'package:pet_shop_manager/screens/certificates.dart';
import 'package:pet_shop_manager/screens/jobs.dart';
import 'package:pet_shop_manager/screens/pets.dart';
import 'package:pet_shop_manager/screens/products.dart';
import 'package:pet_shop_manager/screens/reminders.dart';
import 'package:pet_shop_manager/screens/reports.dart';
import 'package:pet_shop_manager/screens/sell.dart';

import 'demo_seed.dart';

/// The screens in the store listing and on the website, in order: a name
/// for the file and the screen to open (null: the home screen).
List<(String, Widget Function()?)> shotList(Demo d) => [
      ('home', null),
      ('pet', () => PetScreen(id: d.petShown)),
      ('boarding', () => const BoardingScreen()),
      ('grooming', () => const JobsScreen(kind: 'grooming')),
      ('vet_visit', () => JobScreen(id: d.vetShown)),
      ('certificate', () => CertificateScreen(id: d.certShown)),
      ('reminders', () => const RemindersScreen()),
      ('pos', () => const SellScreen()),
      ('schedule', () => const AppointmentsScreen()),
      ('kennels', () => const BoardingScreen(tab: 2)),
      ('stay', () => StayScreen(id: d.stayShown)),
      ('pets', () => const PetsScreen()),
      ('price_list', () => const ProductsScreen()),
      ('reports', () => const ReportsScreen()),
    ];
