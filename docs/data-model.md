# Mashtal data model (Sprint 2)

The app talks to its backend through two interfaces in `lib/data/repositories.dart`:
`AuthRepository` and `MarketRepository`.

`LocalBackend` (`lib/data/local_backend.dart`) implements both and checks the same permissions as `firebase/firestore.rules`. Offline it keeps the data on the device. Since TF-03 (Sprint 3) it is given `FirebaseServices` (`lib/data/firebase_services.dart`): accounts go to Firebase Authentication and all collections below live in Firestore project `mashtal-1`, shared by every device. The screens did not change.

## Firestore collections

| Collection | Document fields | Who can read | Who can write |
|---|---|---|---|
| `users/{uid}` | phone (+966…), name, city, role (`customer`, `nursery`, `professional`, `admin`), partnerId?, createdAt | the user, admin | the user creates their own profile and may edit name and city. The role must be `customer`, or exactly what `partnerAccounts` gives the user's number |
| `partnerAccounts/{+966…}` | role, partnerId? | that number's user, admin | admin. Written by the app when the admin creates, edits or deletes a nursery or professional. The first admin is added by hand |
| `meta/seed` | at | everyone | admin; marks that the demo data was uploaded |
| `plants/{id}` | nameAr, nameEn, scientificName, category, placements[], sun, water, wateringEveryDays, toxic, descriptionAr/En, source, guideBacked, guideSection?, addedBy?, wikiTitle?, photo? | everyone | admin. A nursery may add a plant missing from the list (`guideBacked: false`, `addedBy` = its id) and delete the plants it added |
| `nurseries/{id}` | nameAr, nameEn, city, district, phone, hours, status (`pending`, `verified`, `suspended`), rating, ratingCount, lat?, lng? (map point for directions, US-18) | everyone if verified, otherwise the admin and the nursery itself | admin. New nurseries must start as `pending` |
| `professionals/{id}` | nameAr, nameEn, cities[], services[], phone, status, rating, jobsDone, lastRatedBooking? | same as nurseries | admin. The professional may change only their own services and cities. A customer confirming a job (US-32), in the same batch, adds one to `jobsDone` and sets `rating` to the new average; `lastRatedBooking` names that booking so the rules can check it was just confirmed with that rating |
| `listings/{id}` | nurseryId, plantId, price (SAR), quantity, hidden, public, photo? | everyone if `public`, plus the admin and the owning nursery | the owning nursery, which can also delete it. `public` must equal `nursery verified` |
| `reservations/{id}` | customerId, customerName, customerPhone, nurseryId, items[] (listingId, plantId, quantity, price), createdAt, status (`pending`, `accepted`, `rejected`, `pickedUp`), acceptedAt?, rejectReason? (`outOfStock`, `other`), rejectedAt?, pickedUpAt? | the customer, that nursery, admin | a customer creates their own, one per nursery, always `pending` (US-16). That nursery accepts it (sets `acceptedAt`; held 48 hours from then, OD-01) or rejects it with a reason, only while pending (US-17). It marks an accepted one `pickedUp` (US-20) |
| `bookings/{id}` | customerId, customerName, customerPhone, professionalId, service, gardenPlantId, plantId, visitAt (start of the slot), slot (`morning` 8–12, `afternoon` 12–4, `evening` 4–8), createdAt, status (`requested`, `accepted`, `rejected`), price? (SAR), acceptedAt?, rejectedAt?, doneAt?, workDone?, advice?, confirmedAt?, proRating?, jobRating? (1–5) | the customer, that professional, admin | a customer asks a verified professional who offers the service to visit one of the customer's own garden plants, always `requested` (US-29). The visit must start at least 24 hours later; this and the 24-hour answer window are checked by the app. That professional accepts it with a `price` inside `priceRanges/{service}` (OD-08) or rejects it, only while `requested` (US-30); the price cannot change afterwards. It marks an accepted job `done` with `workDone` (required, up to 130 characters) and `advice` (optional), from the visit day on (US-31; the day is checked by the app). The customer confirms a `done` job once with `proRating` and `jobRating` 1–5 (US-32); a done job not confirmed within 72 hours is shown as closed without a rating, worked out by the app (OD-09) |
| `garden/{id}` | ownerId, plantId, addedAt, source (`pickup`, `manual`), quantity, reservationId?, nurseryId?, lastWateredAt? | the owner; the professional of an accepted job for it (US-22 AC-02) | the owner adds plants bought elsewhere (`manual`), records waterings and removes plants (US-21). The owner's app also adds the plants of each of their reservations the nursery marked picked up (`pickup`, US-20): the nursery cannot write a customer's garden, and there are no Cloud Functions on the free plan. A removed picked-up plant keeps its document with `removedAt` so it is not added again |
| `history/{id}` | ownerId, gardenPlantId, kind (`watered`, `note`, `photo`, `proFeedback`, `check`), at, text?, photo?, sourceName?, bookingId? | the owner; the professional of an accepted job for that plant (see `historyAccess`) | the owner adds waterings and notes to their own garden plants; entries are never changed (US-22). A finished job's feedback (`proFeedback`, id `h-<booking>`) is added by the customer's own app from their `done` booking for that plant, because the professional cannot write a customer's history (US-31). An Ask Mashtal check (`check`, US-25) holds the likely cause and steps, and may keep the checked photo (base64, location removed, ≤ 400 KB). A professional with an accepted, done or confirmed booking for the plant reads it, read only (US-22 AC-02) |
| `historyAccess/{gardenPlantId}_{professionalId}` | professionalId, gardenPlantId, bookingId | that professional | written by the professional's app before it opens a job's plant history; the rules check that the booking is theirs, is for that plant and is accepted, done or confirmed, then let them read `garden/{gardenPlantId}` and its `history` entries (US-22 AC-02) |
| `priceRanges/{service}` | min, max (SAR) | everyone | admin, with min < max. A change applies to answers given from then on; an accepted booking keeps the `price` agreed at acceptance (US-13 AC-02) |
| `plantEdits/{id}` | plantId, field, oldValue, newValue, editorId, editorName, at | admin | admin creates entries as themselves; entries can never be changed or deleted (US-14) |

## Why `listings.public` exists

Firestore rules cannot join documents inside a query. So each listing stores whether customers may see it: its nursery is verified. A hidden listing stays public: customers see it as "not available", and a cart line on it stays in the cart, flagged and left out of the reservation (US-06 AC-02, US-15 AC-02). Before 4 Dec 2026 hidden listings were not public, so a hidden item silently disappeared from customers' carts.

The rules reject any write where `public` does not match that fact. When the admin changes a nursery's status, the admin's client (later, a Cloud Function) updates `public` on that nursery's listings.

## Seed data

Seed data lives in `lib/data/seed/`:

- `plants_seed.dart`: 37 species. 30 outdoor species are from the RCRC *Manual of Riyadh Plants* and record their portrait page in `guideSection`. 3 native outdoor plants without a portrait in the manual and 4 common houseplants are labelled "not guide-backed" (OD-03). Toxicity follows the ASPCA list (OD-10). Online, a knowledge-base plant takes only the admin-editable fields from its Firestore document; names, descriptions and the citation come from the app.
- `seed_data.dart`: invented demo data, namely 5 nurseries (one pending), 5 professionals (one pending), 43 listings, 4 price ranges and 5 demo accounts.

## Photos

Guide plants show a photo from Wikipedia, loaded in the browser from the article named by the plant's scientific name (or `wikiTitle`), with a credit link. A nursery can add its own photo to a listing or to a plant it added. The photo is a small base64 JPEG kept in the document's `photo` field. Cloud Storage would need the paid Blaze plan, so it is not used.

## Sign-in

The code is still shown on screen (no SMS). After a correct code the app signs in to a Firebase Email/Password account named after the number, e.g. `966500000001@phone.mashtal.app`, creating it on the first visit. The rules read the number from that email. This does not truly prove the user owns the phone; it was chosen so the demo needs no paid SMS.

## Reservation notices (US-19)

Push notifications need Cloud Functions, which need the paid Blaze plan, so Sprint 3 stays on the free plan with in-app notices instead. The customer's app works them out from the reservations it already receives (`lib/logic/notices.dart`): *accepted* at `acceptedAt`, *rejected* at `rejectedAt`, a reminder 6 hours before the hold ends, and *expired* once `acceptedAt` + 48 hours has passed (the expiry replaces the reminder). The app re-checks the clock every 30 seconds, so a notice appears within a minute while it is open. Which notices a customer has seen is kept on the device.

## Professional requests (US-29)

A request the professional has not answered 24 hours after it was sent has expired (OD-07). There are no scheduled Cloud Functions on the free plan, so nothing rewrites the document: the app works it out from `createdAt`, shows the request as *No answer*, adds an in-app notice for the customer and offers the other professionals for the same plant and service (`/garden/care?...&except=<professional>`).

When the professional answers (US-30), the customer's app shows a notice the same way: *accepted* at `acceptedAt` with the agreed price, or *rejected* at `rejectedAt` with the other professionals offered. The professional answers from the **Jobs** tab.


## Ask Mashtal (US-25)

The photo check asks Gemini (`gemini-3.5-flash-lite`) through **Firebase AI Logic** (Gemini Developer API, free on the Spark plan). There is no API key in the app or the repository: the Gemini key lives in Firebase, and **Firebase App Check** with reCAPTCHA Enterprise (Google Cloud Fraud Defense; free tier on Spark) lets only the Mashtal web app call it. The site key (public by design) is in `lib/main.dart` and registered in App Check. Classic reCAPTCHA v3 is deprecated in App Check. The offline demo has no Firebase, so there the screen says the check is not available. (An earlier version put a Gemini API key in the web build; Google detected and revoked it. Never pass an API key to the web build.) Before sending, the app accepts JPEG or PNG up to 5 MB and removes the photo's metadata (EXIF, which holds the GPS location, and PNG text chunks). The customer answers three guided questions (what they see, since when, watering lately); there is no free-text chat.

Before a result is shown (US-26), the app keeps at most 4 steps and scans them, in Arabic and English, for words naming a pesticide or restricted treatment (`mentionsTreatment` in `lib/logic/photo_check.dart`). A match makes the case regulated, so no home steps are shown or saved. No answer within 10 seconds is reported as a timeout.

When the model reports the photo as blurry, dark or not of a plant (US-27), the app shows a retake request with photo tips instead of a cause, saves nothing to history, and keeps the chosen plant and answers for the new photo.

A clear photo whose result is regulated, marked hard to fix, or below 0.6 confidence (`minConfidence`) is escalated (US-28): the result shows the likely cause and why it needs a professional, with no home steps, and a "Find a treatment professional" button that opens the professionals list filtered to treatment for that plant. The history entry records the reason.
