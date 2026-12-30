const managerReleaseNotes = <String, List<String>>{
  '1.125.0+147': ['Enter the amount received and preview the balance before emailing a booking confirmation.'],
  '1.124.0+146': [
    'Choose a booking confirmation photo from each trip gallery in Photos & video, or keep automatic selection.',
  ],
  '1.123.0+145': [
    'Preview booking confirmations with calendar invitations, pause automatic emails and check sending status in Bookings.',
  ],
  '1.122.0+144': [
    'Edit and share departure acknowledgements, track individual responses and export records from Pickup check-ins.',
  ],
  '1.121.0+143': [
    'Choose automatic trip matching or paste a custom itinerary link for each departure in Pickup check-ins.',
  ],
  '1.120.0+142': [
    'Schedule a trip banner to start when the current campaign ends.',
  ],
  '1.119.0+141': [
    'Choose a trip in Festival campaign to follow its published name, photo and next available departure automatically.',
  ],
  '1.118.0+140': [
    'The Varkala banner follows the linked trip name. Other banners can use a blank headline to do the same.',
  ],
  '1.117.0+139': [
    'Load the January Varkala sunset banner in Festival campaign. It stays off until you enable and publish it.',
  ],
  '1.116.0+138': [
    'Enable optional government ID photos separately for each departure in Pickup check-ins.',
    'Uploads are off by default. View photos on the organizer or assigned captain web roster.',
  ],
  '1.115.0+137': [
    'Move bookings and checkout enquiries into Deleted or Duplicates and restore them later.',
    'Keep verified payments, seat confirmations and linked lead history intact.',
  ],
  '1.114.0+136': [
    'Delete checkout enquiries or mark them as duplicates after confirmation.',
    'Restore enquiries from Deleted or Duplicates with their earlier follow-up status.',
    'Converted bookings and payments stay protected.',
  ],
  '1.113.0+135': [
    'Sign in once for Bookings, payments, Checkout Leads and Customer Journey.',
    'Resume Pickup check-ins separately after restarting Manager.',
    'Retry a saved session after a connection problem without storing passwords.',
  ],
  '1.112.0+134': [
    'Verify a full payment or advance and turn a checkout lead into a confirmed booking.',
    'Track converted leads, payment methods and remaining balances.',
  ],
  '1.111.0+133': [
    'Filter checkout leads by outcome in one tap and see counts for the selected trip and date.',
    'See group size and quoted total before opening traveller details.',
    'Export filtered leads and record follow-up notes from Bookings → Checkout Leads.',
  ],
  '1.110.0+132': [
    'Review checkout leads grouped by trip and sort departures in either direction.',
    'Track Booked, Not booked and Needs follow-up separately from payment verification.',
  ],
  '1.109.0+131': [
    'Open Checkout Leads in Bookings to review travellers and matching payment reports.',
    'Filter leads, call or open WhatsApp, save private follow-up notes and export to Excel.',
  ],
  '1.108.0+130': [
    'Create reusable festival pop-ups with Trip Manager controls.',
    'Choose library photos, campaign dates, countdowns, links and optional animations.',
    'Preview, publish, enable or disable a festival campaign from Website settings.',
  ],
  '1.107.0+129': [
    'Choose six trip views, including Details on desktop and Medium cards on mobile.',
    'Choose visible columns and keep your layout on this device.',
    'Edit dates, prices and payment accounts from the catalogue.',
  ],
  '1.106.0+128': [
    'Reorder custom pickup points by dragging or using Move up and Move down.',
    'Compare times and landmarks before applying the order to your draft.',
  ],
  '1.105.0+127': [
    'Choose Classic or Explorer in Homepage designer and preview before publishing.',
    'Arrange collections, schedule promotions and customize banner motion.',
    'Compare homepage engagement and submissions in Customer Journey.',
  ],
  '1.104.0+126': [
    'Arrange YouTube videos with photos and select gallery thumbnails.',
    'Set remaining seats by departure and review your trip on three screen sizes.',
    'Compare layout and video engagement in Customer Journey.',
  ],
  '1.103.0+125': [
    'Choose Classic or Cinematic in Photos, preview the gallery and arrange sections.',
    'Set the website default in Trip gallery settings.',
  ],
  '1.102.0+124': [
    'Recover payment drafts after trip ID changes and choose which account to keep.',
  ],
  '1.101.0+123': [
    'New trips and copies get readable IDs based on the trip name.',
    'Data Health flags IDs that may no longer match their trip.',
  ],
  '1.100.0+122': [
    'Customer Journey filters and revenue reports show published trip names.',
  ],
  '1.99.0+121': [
    'Reorder pinned Home tools with arrows and browse shortcuts by task.',
    'Open bookings, check-in, payments and Customer Journey from Travellers.',
    'Find tools using phrases like hourly analytics, backup UPI or check-in Excel.',
  ],
  '1.98.0+120': [
    'Customer Journey stays signed in on this device across app restarts.',
    'Use Sign out in Customer Journey to forget the saved session.',
  ],
  '1.97.0+119': [
    'Switch between trip routing, UPI and QR, coupons and preview.',
    'Clear check-in filters together and reset booking searches to page one.',
    'Collapse Customer Journey filters while keeping the date range visible.',
    'Jump to connection, website, appearance and help settings.',
  ],
  '1.96.0+118': [
    'Filter Home by trips, travellers, website or workspace.',
    'Open Check-in directly on the roster and search by trip or date.',
    'Find setup, captain access and WhatsApp in separate tabs.',
    'Search WhatsApp message titles and default wording.',
  ],
  '1.95.0+117': [
    'Choose 2–30 seconds per homepage destination. The default is 3 seconds.',
    'Trip gallery timing stays independent.',
  ],
  '1.94.0+116': [
    'New trips and blank departure cities default to Bengaluru.',
    'Choose a departure city or type another city in the website card editor.',
    'Choose 2–30 seconds per trip gallery photo. The default is 3 seconds.',
  ],
  '1.93.0+115': [
    'Open WhatsApp copy & paste from the toolbar or Check-in.',
    'Choose a trip and adapt enquiry, itinerary, pickup and stay messages.',
    'Keep your own template edits on this device.',
  ],
  '1.92.0+114': [
    'Choose a trip in WhatsApp copy & paste for booking steps and everyday messages.',
    'Paste Google Maps links, copy review text and preview selected reviews.',
    'Manage group payments and balance overrides in Check-in.',
  ],
  '1.91.0+113': [
    'Review group payments and planned UPI or cash collections in Check-in.',
    'Override a balance in Captain details or clear the override to unlock it.',
  ],
  '1.90.0+112': [
    'See checkout progress, companion details and validation issues in Customer journey.',
    'Compare completion times, UPI taps and payment returns by trip and device.',
  ],
  '1.89.0+111': [
    'Review WhatsApp drafts for bookings, pickup reminders, balances and captain handovers before sharing.',
    'Edit or disable templates under Check-in and share itineraries from Trips.',
  ],
  '1.88.0+110': [
    'Tap the publish status on phones to see edited trips and changed fields.',
    'Open a trip directly from the draft overview and find Duplicate a departure under Check-in.',
  ],
  '1.87.0+109': [
    'Choose separate trip card and trip page crops for each device.',
    'Compare bookings and journeys, review traffic changes and export Excel reports.',
    'Review local drafts, restore published trip catalogues and see boarding totals across departures.',
  ],
  '1.86.0+108': [
    'Create captain logins directly from a departure in Check-in.',
    'Copy the captain link, reveal saved passwords and check access expiry.',
  ],
  '1.85.0+107': [
    'Trips shows saved payment account selections and marks unpublished assignments as Draft.',
    'On phones, the UPI account has its own line below the trip details.',
  ],
  '1.84.0+106': [
    'Save local draft now confirms the result and offers Save to workspace for trips.',
    'Keep your manual save point when automatic recovery saves the original text.',
  ],
  '1.83.0+105': [
    'Drag multiple trips in Recommended and undo individual moves.',
    'Review the final order and publish it together with your trip edits.',
  ],
  '1.82.0+104': [
    'Choose Next departure or Recommended as the homepage default under Trip order.',
    'Drag trips in Recommended to review and publish a new homepage order.',
    'Recommended in Trips follows Explore Destinations, with hidden trips last.',
  ],
  '1.81.0+103': [
    'Recommended follows the homepage Explore Destinations order in Trips.',
    'Hidden trips stay editable below the public trips. File order shows the original list.',
  ],
  '1.80.0+102': [
    'Follow captain boarding progress with optional 30-second refresh.',
    'Check balances, room assignments and requests with departure task filters.',
    'Copy a departure handover with boarding counts by pickup point.',
  ],
  '1.79.0+101': [
    'Jump from the largest drop-off to affected trips in Customer journey.',
    'Rank trips by drop-off count or percentage and filter small samples.',
    'Compare payment submission rates by traffic source and device.',
  ],
  '1.78.0+100': [
    'Pin favourite tools on Home and reopen recently edited trips.',
    'Review bulk standard fare and visibility changes before updating drafts.',
    'Edit fares across trips on one departure day, or tap a calendar trip to manage its departures.',
    'Choose which sections to include when duplicating a trip.',
  ],
  '1.77.0+99': [
    'Upload multiple public photos and retry failed uploads from the library.',
    'Find photo placements, duplicates and unused candidates. Tag or hide multiple photos locally.',
    'Replace photos in selected trip drafts and restore previous placements from photo history.',
    'Crop a library photo, zoom in or adjust an existing device cover before saving.',
  ],
  '1.76.0+98': [
    'Select trips, compare edits and restore a draft from Review & publish.',
    'See the publishing mode, elapsed time and retry failed steps for the latest version.',
    'Send large trip photos to Cloudflare with smaller GitHub previews and automatic retries.',
  ],
  '1.75.0+97': [
    'Search all check-ins by trip or traveller. Rename, close and reopen departure lists.',
    'See and change UPI accounts from Trips, with optional departure overrides.',
    'Review reported accounts and verified amounts by account across booking pages.',
  ],
  '1.74.0+96': [
    'See brochure opens, downloads, share actions and trip shortcut clicks in Customer Journey.',
  ],
  '1.73.0+95': [
    'Keep crop edits open if upload fails and preview the saved crop immediately.',
  ],
  '1.72.0+94': [
    'Read more of each trip name and location on narrow phones.',
    'Scan prices and departure dates together on desktop trip cards.',
  ],
  '1.71.0+93': [
    'Open departures, traveller check-in and Customer Journey directly from More on phones.',
    'Press Ctrl+K on desktop to find a tool, including homepage hero and traveller collage editing.',
  ],
  '1.70.0+92': [
    'Crop the existing default photo for any device slot without uploading the original again.',
  ],
  '1.69.0+91': [
    'Crop device-specific homepage hero photos, story covers and traveller collage photos.',
    'Find your tasks sooner in the phone menu and see clearer editing section descriptions.',
  ],
  '1.68.0+90': [
    'Crop, upload and preview individual covers for small phones, large phones, tablets and desktops.',
    'Browse device cover sections in the photo library.',
  ],
  '1.67.0+89': [
    'Find daily tasks and workspace status in a clearer Home dashboard.',
    'Open Customer Journey from the Home dashboard.',
    'See key Customer Journey metrics across every report.',
  ],
  '1.66.0+88': [
    'Open the relevant departure or checkout report from the largest drop-off card.',
  ],
  '1.65.0+87': [
    'Compare payment submissions per 100 active sessions across the same weekdays.',
  ],
  '1.64.0+86': [
    'Compare each booking step with the previous step or with all trip journeys.',
  ],
  '1.63.0+85': [
    'Customer Journey report filters use a responsive layout for phone and desktop.',
  ],
  '1.62.0+84': [
    'Compare matched weekdays before and after a website release in Customer Journey.',
  ],
  '1.61.0+83': [
    'Compare date selections and checkout starts for individual departures in Customer Journey.',
  ],
  '1.60.0+82': [
    'Compare checkout errors by platform and screen width when the device breakdown is available.',
  ],
  '1.59.0+81': [
    'See expected travellers and missing pickup choices, and copy check-in counts for captain handover.',
  ],
  '1.58.0+80': [
    'Set fares or update availability for several dates on one trip. Preview the selected departures before saving a draft.',
  ],
  '1.57.0+79': [
    'Compare Customer Journey by platform, browser and screen width when device analytics data is available.',
  ],
  '1.56.0+78': [
    'Preview the trip card and gallery image crops on phone, tablet and desktop before publishing.',
  ],
  '1.55.0+77': [
    'See the exact change, workflow result and time in a publishing receipt, with a link to the workflow details.',
  ],
  '1.54.0+76': [
    'Find payment review, missing dates and publishing failures near the top of the dashboard.',
    'Open captain access, pickup lists and bookings for a selected departure.',
  ],
  '1.53.0+75': [
    'Set Customer Journey to Today, Yesterday, 7 days, or Mobile only from the report shortcuts.',
    'Use By trip to compare booking steps and filter to trips with dates currently available.',
  ],
  '1.52.0+74': [
    'Dashboard shortcuts are grouped under Trip planning, Bookings & travellers, and Website & publishing.',
    'Open Check-in directly from the dashboard. The shortcut cards adapt to the available width.',
  ],
  '1.51.0+73': [
    'Find a tool now searches individual tasks and opens their editor sections.',
    'The Guide explains where to set a price for a single departure.',
  ],
  '1.50.0+72': [
    'Find Check-in, Reports, Publishing, and App settings in separate navigation sections.',
    'Search the Manager guide for tasks and jump to the relevant editor.',
    'See the saved duration on each trip card in the Trips list.',
  ],
  '1.49.0+71': [
    'See payment reports, pending reviews, and confirmed bookings separately in Customer Journey.',
    'Find a specific next check for the biggest booking funnel drop-off.',
  ],
  '1.48.0+70': [
    'Choose a trip duration preset for 2 Days / 1 Night or 3 Days / 2 Nights.',
  ],
  '1.47.0+69': [
    'Set balances to collect, room allocations, and special requests for the captain roster.',
  ],
  '1.46.4+68': [
    'Reorder trip highlights using drag handles or the move menu.',
    'Itinerary rows display each saved Day label once.',
    'See public URL conflicts while editing, before saving or publishing.',
  ],
  '1.46.3+67': [
    'Download the selected departure’s check-in roster as an Excel workbook.',
  ],
  '1.46.2+66': [
    'Search departure check-ins by traveller name or phone number.',
    'Filter the roster by pickup point and use the labelled Manage menu to edit or remove a party.',
  ],
  '1.46.1+65': [
    'Keep valid itinerary choices such as OR when scanning and repairing trip data.',
  ],
  '1.46.0+64': [
    'The About screen lists three planned improvements for departure check-in.',
  ],
  '1.45.4+63': [
    'Find separate sections for traveller check-ins, packing checklists, and captain access.',
    'Open the departure packing editor directly from Check-in.',
  ],
  '1.45.3+62': [
    'Add, edit, and remove traveller check-ins from a departure roster.',
    'Update contact details, party size, traveller names and pickup stops in Manager.',
  ],
  '1.45.2+61': [
    'See additional traveller names under each lead traveller in Check-in.',
  ],
  '1.45.1+60': [
    'Review check-ins, party sizes, pickup stops and phone numbers inside Manager.',
    'Open closed departure lists, copy the shared link, and call travellers from the list.',
  ],
  '1.45.0+59': [
    'Create, find, and share departure pickup lists from the dedicated Check-in section.',
    'Open earlier lists or set up read-only access for a captain.',
  ],
  '1.44.4+58': [
    'Choose reusable pickup points and packing items for the website Pickup organizer.',
  ],
  '1.44.3+57': [
    'Start a new weekly pickup list from Manage departures.',
  ],
  '1.44.2+56': [
    'Open Manage pickup lists from a departure to share check-in links and generate captain access.',
  ],
  '1.44.1+55': [
    'Reorder Inclusions, Exclusions and Things to Carry in the trip editor.',
  ],
  '1.44.0+54': [
    'Open the captain’s Pickup List from a departure and see confirmed travellers grouped by stop.',
    'Copy a pickup message for the trip group or open a private WhatsApp chat from the list.',
  ],
  '1.43.1+52': [
    'Open the departure workspace straight from a trip card.',
  ],
  '1.43.0+51': [
    'Review the oldest pending payments first across all pages and open them from Customer Journey without signing in again.',
    'Keep your report visible during refresh and see when it was last updated.',
    'Open a departure workspace to compare draft and published details and find bookings.',
  ],
  '1.42.0+50': [
    'Jump to today or yesterday in Customer journey and read hourly totals in a weekday list.',
    'See the busiest hour for sessions or submissions.',
    'Copy a published trip link from the trip card menu or copy the URL beside the slug in the editor.',
  ],
  '1.41.0+49': [
    'Sort the trip workspace by price and restore website order with Clear filters.',
  ],
  '1.40.0+48': [
    'Compare matching weekdays and view an hourly IST activity heatmap when available.',
    'See unmet trip demand, inspect per-trip conversion and open pending payment reviews.',
  ],
  '1.39.0+47': [
    'Find the biggest booking funnel drop-off and switch between Overview, Traffic and Checkout & payments in Customer journey.',
    'Compare sessions and payment detail submissions by date in India time.',
    'See the report’s selected dates and reset filters in one tap.',
  ],
  '1.38.0+46': [
    'Hide Coming soon trip cards from your website in Trip discovery.',
    'Choose story covers and publish them together with your homepage edits.'
  ],
  '1.37.0+45': [
    'Jump straight to website settings such as Story highlights, Trip order and Calendar on a phone.',
    'See what each trip section contains before opening it.',
  ],
  '1.36.0+44': [
    'Upload a story cover or choose a photo from the library.',
    'Preview the circular cover before saving the story.',
    'Add a YouTube video or Instagram Reel to a trip.'
  ],
  '1.35.0+43': [
    'Open Guide from Home, More or the desktop sidebar.',
    'Find step-by-step paths for trip editing, website settings, bookings and publishing.',
    'Tap a guide task to open its screen or website editing section.',
  ],
  '1.34.0+42': [
    'About shows the release notes for the installed version and build.',
    'Home has shortcuts for website editing and Customer journey.',
    'Trip discovery, trip order and slideshow each have their own section.',
    'Edit and publish date, trip card and mobile tab colours separately.',
    'Manage Instagram story highlights and their visibility in Website content.',
  ],
  '1.33.0+41': [
    'Open website editing and Customer journey directly from Home.',
    'Find trip discovery, trip order and slideshow in separate sections.',
    'Publish date, trip card and mobile tab colours independently.',
  ],
  '1.32.0+40': [
    'Add, edit and reorder Instagram story highlights in Website content.',
    'Turn homepage story highlights on or off without losing your entries.',
  ],
  '1.31.0+39': [
    'Choose whether the website shows the Trip type filter row.',
    'Use the dedicated Pickup points and Packing & inclusions trip sections.',
  ],
};
