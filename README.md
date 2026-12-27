# Quantum Pet Shop: free offline pet shop, grooming, vet and boarding management

Management software for pet shops, grooming salons, vet clinics and pet hotels on Android and Windows. It runs fully offline: pets, customers, orders, stays and the price list stay in a database on the phone, tablet or PC, and one Windows PC can serve the shop's other devices on the local network.

**Website:** [docs/](docs/index.html), for https://codejq.github.io/pet-shop/ · [Privacy policy](docs/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

<p>
<img src="docs/screenshots/small/en-home.jpg" width="180" alt="Home">
<img src="docs/screenshots/small/en-pet.jpg" width="180" alt="Pet file">
<img src="docs/screenshots/small/en-boarding.jpg" width="180" alt="Boarding">
<img src="docs/screenshots/small/ar-vet_visit.jpg" width="180" alt="Vet visit in Arabic">
</p>

## Features

- **Pet files and identification**
  - Photo (camera or gallery, shrunk to a small JPEG), species, breed, sex, neutered, birthday with the age and the age in human years, colour, markings and weight.
  - Microchip (15 digits, ISO 11784/11785) with its country or maker code, implant date and site, tag, tattoo, passport and registration or pedigree numbers. A chip, tag, passport or `PET42` code opens the pet's file, by typing or scanning.
  - Allergies shown in red wherever the pet appears, medical conditions, diet, behaviour, own vet and insurance. Pets can be marked deceased, lost or transferred.
- **Passports, ID cards and certificates**
  - A pet passport (A4) with owner, marking, rabies and other vaccinations, parasite treatments and examinations, numbered `PP-year-00001`, with a QR code.
  - A card-size pet ID (85.6 x 54 mm, two sides) with the photo, chip, QR code and the owner's phone, and a vaccination record and full medical history.
  - Health, travel, vaccination, microchip, ownership transfer, adoption, boarding and training certificates, numbered by kind (`HC-2026-00001`, `TC-`, `OC-`...), with the findings, validity, the vet's licence, signatures and a QR code. An ownership or adoption certificate moves the pet to the new owner. Certificates can be voided and stay on file.
- **Vaccinations and treatments:** vaccines, deworming, flea and tick and other treatments with batch, maker, vet and next due date. The newest dose of each counts, and what is due shows on the home screen and in reminders.
- **Grooming, vet visits, daycare and training (service orders)**
  - Check-in with the weight, the request with one-tap common requests for each kind, a health check of coat, skin, fleas, ticks, eyes, ears, nose, teeth, nails, paws, body condition, hydration, mobility and behaviour (OK, watch, needs care), belongings, the station, the groomer or vet, the ready time and urgent orders.
  - Status from checked in to check, owner's approval, in care, waiting, ready for pick-up and picked up, with estimates the owner approves line by line by WhatsApp.
  - Vet visits with temperature, heart and breathing rates, findings, treatment, medicines (drug, dose, how often, how long, route) on a printed A5 prescription, vaccines given during the visit, a re-check date and free follow-up visits.
  - The next grooming or visit is set at hand-over and the pet shows as due on that day.
- **Boarding and pet hotel**
  - Kennels by kind (dogs, cats, small pets, birds) and size with a nightly rate, and a grid of free, booked and taken kennels.
  - Bookings with a clash check, vaccines checked at check-in (required or not), feeding, medicine, belongings and an emergency contact, and a printed A5 care card with a tick sheet for each day.
  - A daily log (fed, walk, medicine, play, potty, brushed, vet check, note) that can go to the owner as an update, a deposit kept as prepaid credit, extending a stay, moving kennels, check-out to the invoice by nights, and a boarding certificate.
- **Messages:** twelve templates in the shop's own words (checked in, estimate, ready, thank you, booking, reminder, vaccine due, visit due, pet birthday, boarding check-in, daily update, ready to go home), sent by WhatsApp, SMS or email, or copied. Every message sent is kept on the customer's file and in the reminders screen.
- **Reminders screen:** vaccines due, upcoming bookings, pets leaving boarding, visits due and pet birthdays, each one tap from its message.
- **Point of sale and stock**
  - Products (food, accessories, medicines) with barcode, brand, species, stock and expiry date, services, animals for sale with a health guarantee in days, and other charges. Expiring stock shows in the stock report.
  - Selling an animal can open its pet file for the buyer and issue the ownership certificate.
  - 80 mm or 58 mm thermal receipts with the pet, A4 tax invoices, pet tags, part payments, prepaid credit and the cash drawer. Direct printing to a network receipt printer (ESC/POS on port 9100).
  - A sample price list with food, accessories, grooming, vet and boarding services, animals and kennels is added on the first start, in Arabic or English.
- **Bookings:** grooming, vet visits, boarding, daycare, training and pet taxi pick-ups and drop-offs by time and staff member, with a clash check, confirmations and reminders.
- **Customers:** found by phone, name, ID number or pet name, with their pets, orders, stays, invoices, bookings and messages, a discount, business details (CR and VAT number) and a statement.
- **Shop server for several devices:** turn on the shop server on the Windows PC in Settings › Shop server. The counter, grooming tables, the clinic and the staff's phones on the same network connect by scanning its code, and every device sees the same pets, orders and stays.
- **Staff:** reception, groomers, vets with their licence number, vet technicians, kennel keepers, trainers, cashiers, drivers and managers, with working hours, salary and commission. With one person, nothing asks for staff.
- **Saudi Arabia (ZATCA):** tax invoices with the QR code, and Phase 2 (Fatoora) signing and reporting with a credit note when a signed invoice is voided.
- **Reports** with PDF export: service orders, sales mix, staff work, pets, boarding (nights sold, occupancy, by kennel and species), vaccinations, animals for sale, bookings, staff, customers, sales, profit by item, tax, expenses, purchases, balances and stock.
- **Purchases, expenses and backup** of the whole database to a single file.

## Windows

- **Install:** `quantum-pet-shop-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumPetShop`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- **Shop server:** listens on port 8787 (changeable) and answers discovery on UDP 8788. Windows may ask to allow it through the firewall the first time.
- `QUANTUM_PET_SHOP_DB` set to a file path makes the app use that database file instead.

## Screenshots and icon

- `flutter test tool/screenshots/shots_test.dart --dart-define=SHOTS_OUT=/tmp/shots` renders the demo shop on phone and Windows sizes in both languages, and `python3 tool/screenshots_to_docs.py /tmp/shots` puts them on the website and in `store/play`.
- The Screenshots workflow takes the same pictures on an Android emulator.
- `python3 tool/icon/make_icon.py` draws the icon and `python3 tool/icon/feature_graphic.py` the Play feature graphics.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings. The species pictures come from Noto Color Emoji ([licence](assets/species/LICENSE.txt)).

You can use the app for free, including to run a workshop or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-pet-shop.iss`](installer/quantum-pet-shop.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.
- [`.github/workflows/screenshots.yml`](.github/workflows/screenshots.yml) takes the store and website screenshots on an Android emulator, in English and Arabic.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name pet_shop_manager --platforms android .
flutter pub get
flutter run
```
