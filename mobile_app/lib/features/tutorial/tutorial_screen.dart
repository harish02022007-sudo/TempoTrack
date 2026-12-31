import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class _TutorialChapter {
  final String badge;
  final String duration;
  final IconData icon;
  final Color color;
  final String titleTa;
  final String titleEn;
  final List<String> stepsTa;
  final List<String> stepsEn;
  final String tipTa;
  final String tipEn;

  const _TutorialChapter({
    required this.badge,
    required this.duration,
    required this.icon,
    required this.color,
    required this.titleTa,
    required this.titleEn,
    required this.stepsTa,
    required this.stepsEn,
    required this.tipTa,
    required this.tipEn,
  });
}

/// Interactive 14-chapter Tamil/English visual walkthrough for drivers.
/// Shown automatically ONCE after a driver logs in for the first time,
/// and always replayable from More -> App Guide.
class TutorialScreen extends StatefulWidget {
  final VoidCallback onComplete;
  final bool isFirstLogin;

  const TutorialScreen({
    super.key,
    required this.onComplete,
    this.isFirstLogin = false,
  });

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  final PageController _pageCtrl = PageController();
  int _currentIndex = 0;

  static const List<_TutorialChapter> _chapters = [
    _TutorialChapter(
      badge: '1 / 14',
      duration: '0:00 – 0:30',
      icon: Icons.person_add_alt_1_rounded,
      color: Color(0xFF2563EB),
      titleTa: 'வரவேற்பு & புதிய கணக்கு பதிவு',
      titleEn: 'Welcome & Registration (OTP)',
      stepsTa: [
        'ஆப்பைத் திறந்து "Sign Up" (பதிவு செய்க) பொத்தானைத் தட்டவும்.',
        'உங்கள் முழுப் பெயர், சரியான Gmail முகவரி, தொலைபேசி எண் மற்றும் கடவுச்சொல் உள்ளிடவும்.',
        'உங்கள் Gmail இன்பாக்ஸ் (அல்லது Spam) சென்று 6 இலக்க OTP எண்ணைப் பெறவும்.',
        'OTP எண்ணை உள்ளிட்டு "Verify OTP" தட்டினால் உங்கள் ஓட்டுநர் கணக்கு தயாராகிவிடும்!',
      ],
      stepsEn: [
        'Open the app and tap "Sign Up".',
        'Enter your full name, valid Gmail address, phone number, and password.',
        'Check your Gmail inbox (or Spam folder) for the 6-digit OTP.',
        'Enter the OTP and tap "Verify OTP" to activate your driver account.',
      ],
      tipTa: 'ஒரே Gmail முகவரிக்கு ஒரு முறை மட்டும் பதிவு செய்தால் போதும். ஒவ்வொரு முறையும் OTP தேவையில்லை.',
      tipEn: 'Verify your Gmail only once during signup. Normal daily logins do not require OTP.',
    ),
    _TutorialChapter(
      badge: '2 / 14',
      duration: '0:30 – 1:00',
      icon: Icons.login_rounded,
      color: Color(0xFF0891B2),
      titleTa: 'உள்நுழைவு & கடவுச்சொல் மீட்டெடுப்பு',
      titleEn: 'Login & Forgot Password',
      stepsTa: [
        '"Sign In" திரையில் உங்கள் Gmail மற்றும் கடவுச்சொல் உள்ளிட்டு உள்நுழையவும்.',
        'கடவுச்சொல் மறந்துவிட்டால் "Forgot Password / First-Time OTP Setup" தட்டவும்.',
        'உங்கள் Gmail-க்கு வரும் 6 இலக்க OTP எண்ணைப் பயன்படுத்தி புதிய கடவுச்சொல் அமைக்கலாம்.',
        'உள்நுழைந்தவுடன் உங்கள் தரவுகள் PostgreSQL கிளவுட்டிலிருந்து தானாகப் புதுப்பிக்கப்படும்.',
      ],
      stepsEn: [
        'Enter your Gmail and password on the Sign In screen.',
        'Tap "Forgot Password / First-Time OTP Setup" if you forgot your password.',
        'Use the 6-digit email OTP to set a new password safely.',
        'Your trips and records sync automatically from PostgreSQL after login.',
      ],
      tipTa: 'முக்கியம்: ஓட்டுநர் கணக்கு Android ஆப்பில் மட்டுமே இயங்கும். Admin கணக்கு வெப் போர்ட்டலுக்கு மட்டுமே.',
      tipEn: 'Driver accounts use the Android app; Main Admin accounts use the Web Portal.',
    ),
    _TutorialChapter(
      badge: '3 / 14',
      duration: '1:00 – 1:40',
      icon: Icons.home_rounded,
      color: Color(0xFF1D4ED8),
      titleTa: 'முகப்புத் திரை (Home Dashboard)',
      titleEn: 'Home Dashboard Overview',
      stepsTa: [
        'மேலே உள்ள "Hi, <பெயர்>!" வாழ்த்து மற்றும் ஆன்லைன்/ஆஃப்லைன் குறியீட்டைப் பாருங்கள்.',
        'நீலப் பெட்டியில் இன்றைய மொத்த வருவாய் மற்றும் இன்று வசூலான தொகை உடனுக்குடன் காட்டப்படும்.',
        'அதற்குக் கீழே இன்றைய பயணங்கள், தூரம் (கி.மீ), நிலுவைத் தொகை மற்றும் "புதிய பயணம்" குறுக்குவழி உள்ளது.',
        'கீழே "சமீபத்திய பயணங்கள்" பகுதியில் உங்கள் கடைசி 4 பயணங்களைத் தேதியுடன் காணலாம்.',
      ],
      stepsEn: [
        'Check your greeting and Online/Offline cloud status at the top.',
        'The hero card displays Today\'s Revenue and Today\'s Collected Cash live.',
        'Quick KPI cards show Today\'s Trips, Distance, Pending Balance, and Add Trip shortcut.',
        'Scroll down to see your 4 most recent trips with dates.',
      ],
      tipTa: 'திட்டமிட்ட பயணம் இருந்தால், பயணம் தொடங்கும் 1 மணி நேரத்திற்கு முன்பு மஞ்சள் எச்சரிக்கை பேனர் தோன்றும்!',
      tipEn: 'Planned trips display an amber reminder banner 1 hour before departure.',
    ),
    _TutorialChapter(
      badge: '4 / 14',
      duration: '1:40 – 2:45',
      icon: Icons.add_circle_outline_rounded,
      color: Color(0xFF059669),
      titleTa: 'புதிய பயணம் — 5 எளிய படிகள்',
      titleEn: 'Add Trip — 5 Simple Steps',
      stepsTa: [
        'படி 1 (பயண விவரம்): தேதி மற்றும் பயண வகையைத் (தொழிற்சாலை, வீடு மாற்றம், கடை, கிடங்கு) தேர்ந்தெடுக்கவும்.',
        'படி 2 (ஏற்றுமிடம் / Pickup): இடத்தின் வகையைத் தட்டவும். சேமித்த நிறுவனத்தைத் தேர்ந்தெடுத்தால் பெயர், முகவரி, தொடர்பு நபர், போன் எண் அனைத்தும் தானாக நிரம்பும்!',
        'படி 3 (இறக்குமிடம் / Destination): ஏற்றுமிடத்திலிருந்து சுயாதீனமாக வேறு எந்த வகையையும் தேர்ந்தெடுக்கலாம் (எ.கா: நிறுவனம் → வீடு).',
        'படி 4 (சரக்குகள்): பொருள் பெயர், அளவு, அலகு (kg, boxes, pieces) சேர்க்கவும். "+ சேர்" தட்டி பல பொருட்களைச் சேர்க்கலாம்.',
        'படி 5 (தூரம் & வாடகை): தூரம் (கி.மீ), நிலை, வாடகை மற்றும் கூடுதல் கட்டணம் உள்ளிட்டு "பயணம் சேமி" தட்டவும்.',
      ],
      stepsEn: [
        'Step 1 (Trip Info): Choose date and transport category.',
        'Step 2 (Pickup): Pick location type. Choose a saved company/customer to auto-fill all 4 fields!',
        'Step 3 (Destination): Independently choose any location type (e.g. Company → House).',
        'Step 4 (Goods Items): Enter item name, qty & unit. Tap "+ Add" for multiple goods.',
        'Step 5 (Distance & Fare): Enter km, status, base & extra charge, then tap Save Trip.',
      ],
      tipTa: 'ஒருமுறை வாடிக்கையாளரைச் சேமிக்க வேண்டுமெனில் "இவரை வாடிக்கையாளர்களில் சேமி" என்ற பெட்டியை டிக் செய்யவும்.',
      tipEn: 'Tick "Save customer for future trips" for one-time customers you want to reuse.',
    ),
    _TutorialChapter(
      badge: '5 / 14',
      duration: '2:45 – 3:15',
      icon: Icons.notifications_active_rounded,
      color: Color(0xFFD97706),
      titleTa: 'திட்டமிட்ட பயணம் & 1-மணி நேர நினைவூட்டல்',
      titleEn: 'Planned Trips & 1-Hour Reminder',
      stepsTa: [
        'நாளை அல்லது வரும் நாட்களுக்குப் பயணம் பதிவு செய்யும்போது நிலையை "திட்டமிடப்பட்டது" (Planned) என்று மாற்றவும்.',
        'உடனே "திட்டமிட்ட நேரம்" என்ற மஞ்சள் பெட்டி தோன்றும் — பயண நேரத்தைத் தேர்ந்தெடுக்கவும்.',
        'பயணத்திற்கு 1 மணி நேரத்திற்கு முன்பு முகப்புத் திரையில் நினைவூட்டல் பேனரும் அலர்ட் செய்தியும் வரும்.',
        '"தொடங்கு" (Mark Started) பொத்தானைத் தட்டினால் பயணம் உடனே "நடைபெறுகிறது" நிலைக்கு மாறும்!',
      ],
      stepsEn: [
        'Set trip Status to "Planned" for upcoming trips.',
        'A Planned Time picker appears automatically — select the exact start time.',
        '1 hour before start time, a reminder banner & SnackBar alert appear on Home.',
        'Tap "Mark Started" to move the trip straight to In Progress.',
      ],
      tipTa: 'நினைவூட்டல்கள் ஆப் திறந்திருக்கும்போது உடனுக்குடன் தோன்றும்.',
      tipEn: 'Reminders check every 30 seconds while the app is open.',
    ),
    _TutorialChapter(
      badge: '6 / 14',
      duration: '3:15 – 3:50',
      icon: Icons.local_shipping_rounded,
      color: Color(0xFF2563EB),
      titleTa: 'பயணங்கள் பக்கம் (Trips)',
      titleEn: 'Trips List, Search & Details',
      stepsTa: [
        'எல்லா பயணங்களும் புதியதிலிருந்து பழைய வரிசையில் (கடைசியாகச் சேர்த்த பயணம் முதலில்) காட்டப்படும்.',
        'மேலே உள்ள தேடல் பெட்டியில் நிறுவனம், சரக்கு, பயண எண் (TRP-2026-...) அல்லது முகவரியைத் தேடலாம்.',
        '"அனைத்தும்", "திட்டமிடப்பட்டது", "நடைபெறுகிறது", "முடிந்தது" என்று நிலை வாரியாக வடிகட்டலாம்.',
        'எந்தப் பயணத்தையும் தட்டினால் தேதி, சரக்குகள், வருவாய், பெற்றது, நிலுவை மற்றும் கட்டண வரலாறு அனைத்தும் தெரியும்.',
      ],
      stepsEn: [
        'Trips are strictly sorted newest first (latest date & trip code on top).',
        'Search by company, goods, trip code, or address.',
        'Filter quickly by All, Planned, In Progress, or Completed.',
        'Tap any trip to view date, pickup/drop info, goods, balance, and payment history.',
      ],
      tipTa: 'ஒவ்வொரு பயண அட்டையிலும் DD/MM/YYYY தேதி மற்றும் நிலுவைத் தொகை தெளிவாக இருக்கும்.',
      tipEn: 'Every trip card clearly displays its DD/MM/YYYY date and unpaid due amount.',
    ),
    _TutorialChapter(
      badge: '7 / 14',
      duration: '3:50 – 4:35',
      icon: Icons.business_rounded,
      color: Color(0xFF0891B2),
      titleTa: 'நிறுவனங்கள் & PDF பில் உருவாக்கி',
      titleEn: 'Companies & PDF Bill Generator',
      stepsTa: [
        '"மேலும் → நிறுவனங்கள்" சென்று "+" பொத்தானைத் தட்டி புதிய நிறுவனத்தைச் சேர்க்கவும்.',
        'நிறுவன பெயர், தொடர்பு நபர், தொலைபேசி மற்றும் முகவரி சேமித்தால் "புதிய பயணம்" பக்கத்தில் அது உடனே தானாக நிரப்ப உதவும்!',
        'ஒவ்வொரு நிறுவன அட்டையிலும் அந்த நிறுவனத்தின் உண்மையான நிலுவைத் தொகை ("நிலுவை" / "தீர்ந்தது" / "பயணங்கள் இல்லை") காட்டப்படும்.',
        'எந்த நிறுவனத்தையும் தட்டினால் 1 மாதத்திற்குள் விருப்பத் தேதியைத் தேர்வு செய்து அழகான **PDF பில்** பதிவிறக்கலாம் அல்லது அச்சிடலாம்!',
      ],
      stepsEn: [
        'Go to More → Companies and tap "+" to save a company once.',
        'Saved companies appear in Add Trip for one-tap auto-fill.',
        'Each card shows real Pending, Settled, or No Trips status.',
        'Tap any company to pick a custom 1-month date range and download a formatted PDF bill!',
      ],
      tipTa: 'நிறுவனத்திற்கு WhatsApp அல்லது மின்னஞ்சல் வழியாக PDF பில்லை நேரடியாக அனுப்பலாம்.',
      tipEn: 'Share generated PDF bills directly to companies via WhatsApp or email.',
    ),
    _TutorialChapter(
      badge: '8 / 14',
      duration: '4:35 – 5:10',
      icon: Icons.payments_rounded,
      color: Color(0xFF0D9488),
      titleTa: 'கட்டணங்கள் (Payments)',
      titleEn: 'Recording Payments & Balances',
      stepsTa: [
        '"மேலும் → கட்டணங்கள்" சென்று "+" (பதிவு) பொத்தானைத் தட்டவும்.',
        'நிலுவை உள்ள பயணத்தைத் தேர்ந்தெடுத்து பெற்ற தொகையை உள்ளிடவும் (பகுதித் தொகை அல்லது முழுத் தொகை).',
        'ரொக்கம் (Cash), UPI அல்லது வங்கி பரிமாற்றம் (Bank Transfer) முறையைத் தேர்ந்தெடுக்கவும்.',
        'சேமித்தவுடன் அந்தப் பயணத்தின் நிலுவைத் தொகையும் நிதி அறிக்கையும் உடனே புதுப்பிக்கப்படும்!',
      ],
      stepsEn: [
        'Go to More → Payments and tap "+" (Record).',
        'Choose an unpaid trip and enter partial or full payment amount.',
        'Select Cash, UPI, or Bank Transfer (optional reference number).',
        'Remaining due balance and Financial Reports update instantly.',
      ],
      tipTa: 'நிலுவைத் தொகைக்கு அதிகமான தொகையைத் தவறாகப் பதிவு செய்யாமல் ஆப் தானாகத் தடுக்கும்.',
      tipEn: 'The app blocks overpayments exceeding a trip\'s remaining balance.',
    ),
    _TutorialChapter(
      badge: '9 / 14',
      duration: '5:10 – 5:55',
      icon: Icons.local_gas_station_rounded,
      color: Color(0xFFDC2626),
      titleTa: 'டீசல் கொள்முதல் & செலவுகள் (மிக முக்கியம்)',
      titleEn: 'Diesel Purchases & Expenses',
      stepsTa: [
        'கீழ் பட்டியில் "செலவுகள்" தட்டினால் இரண்டு பொத்தான்கள் இருக்கும்: "டீசல்" மற்றும் "செலவு".',
        'டீசல் பதிவு செய்ய: பங்க் பெயர், லிட்டர், 1 லிட்டர் விலை மற்றும் ஓடோமீட்டர் அளவு (விருப்பம்) உள்ளிடவும். மொத்தத் தொகை தானாகக் கணக்கிடப்படும்!',
        'செலவு பதிவு செய்ய: சர்வீசிங், இன்ஜின் ஆயில், டயர் மாற்றம், பழுது நீக்கம், காப்பீடு, சுங்கக் கட்டணம் போன்ற வகையைத் தேர்ந்தெடுக்கவும்.',
        'எல்லா டீசல் மற்றும் செலவு பதிவுகளும் தேதியுடன் சேமிக்கப்பட்டு லாபக் கணக்கிலிருந்து சரியாகக் கழிக்கப்படும்.',
      ],
      stepsEn: [
        'Tap the Expenses tab for two actions: Add Diesel and Add Expense.',
        'For Diesel: enter station, litres, price/L, and optional odometer — total auto-calculates.',
        'For Expenses: pick Servicing, Oil, Tyres, Repairs, Parts, Insurance, Tolls, or Washing.',
        'Every entry is dated and automatically deducted from Operating Profit.',
      ],
      tipTa: 'குறிப்பு: டீசல் கொள்முதல் (வாங்கிய தொகை) என்பது எரிபொருள் பயன்பாடு (மைலேஜ்) அல்ல; சரியான கணக்கிற்கு தனித்தனியாகக் காட்டப்படுகிறது.',
      tipEn: 'Diesel Purchases reflect actual cash spent on fuel, tracked separately from maintenance.',
    ),
    _TutorialChapter(
      badge: '10 / 14',
      duration: '5:55 – 6:40',
      icon: Icons.cloud_off_rounded,
      color: Color(0xFF7C3AED),
      titleTa: 'ஆஃப்லைன் பயன்பாடு & ஒத்திசைவு மையம்',
      titleEn: 'Offline Mode, Outbox & Backup',
      stepsTa: [
        'இன்டர்நெட் இல்லாவிட்டாலும் பயப்பட வேண்டாம்! பயணங்கள், கட்டணங்கள், டீசல் மற்றும் செலவுகளை எப்போதும் போலப் பதிவு செய்யலாம்.',
        'எல்லா தரவுகளும் முதலில் உங்கள் போனிலேயே பாதுகாப்பாகச் சேமிக்கப்பட்டு "Outbox வரிசை"யில் காத்திருக்கும்.',
        'இன்டர்நெட் திரும்பியவுடன் "மேலும் → ஒத்திசைவு மையம் → இப்போது ஒத்திசை" தட்டினால் அனைத்தும் PostgreSQL கிளவுட்டில் சேரும் (அல்லது தானாகவே ஒத்திசைக்கும்).',
        'மேலும் "காப்புப்பிரதி (JSON) எடு" பொத்தான் மூலம் உங்கள் போனிலேயே கூடுதல் காப்புப்பிரதியை நகலெடுத்து வைக்கலாம்.',
      ],
      stepsEn: [
        'No internet? Keep recording trips, payments, diesel & expenses normally!',
        'Every record saves locally first and queues safely in the Outbox.',
        'When internet returns, records auto-sync (or tap More → Sync Center → Sync Now).',
        'Use "Export Backup (JSON)" in Sync Center anytime for an extra safety copy.',
      ],
      tipTa: 'முக்கியம்: போனை மாற்றும் முன் அல்லது ஆப்பை நீக்கும் முன் Sync Center-இல் "0 பதிவுகள் காத்திருக்கின்றன" என்று உறுதிசெய்யவும்!',
      tipEn: 'Always check "0 item(s) waiting in Outbox" before switching phones or uninstalling.',
    ),
    _TutorialChapter(
      badge: '11 / 14',
      duration: '6:40 – 7:40',
      icon: Icons.bar_chart_rounded,
      color: Color(0xFF1D4ED8),
      titleTa: 'நிதி அறிக்கைகள் (Financial Reports)',
      titleEn: 'Financial Reports (Full Detail)',
      stepsTa: [
        '"மேலும் → நிதி அறிக்கை" சென்றால் மேலே உள்ள அம்புகள் (< >) மூலம் எந்த மாதத்தின் கணக்கையும் பார்க்கலாம்.',
        'நிகர லாபம் (Operating Profit) = மொத்த வருவாய் − மொத்த செலவுகள். வசூல் விகிதமும் (Collection Rate %) உடனே தெரியும்.',
        'வண்ண KPI பெட்டிகள், "வருவாய் vs வசூல் vs செலவு" பார் வரைபடம் மற்றும் "செலவுப் பங்கீடு" வட்ட வரைபடத்தைக் காணலாம்.',
        '"இன்று vs நேற்று", "குறிப்பிட்ட இரு நாட்களை ஒப்பிடு" (எந்த 2 தேதியும்!) மற்றும் "28 நாள் பயண வரைபடம்" உள்ளது.',
        'வரைபடத்தில் எந்தத் தேதியையும் தட்டினால் அன்றைய எல்லா பயணங்களும் செலவுகளும் தோன்றும் — அங்கேயே **அன்றைய பில் (PDF)** பதிவிறக்கலாம்!',
      ],
      stepsEn: [
        'Switch months with < > arrows to view any month\'s complete P&L snapshot.',
        'Operating Profit = Revenue Earned − Total Expenses, with live Collection Rate %.',
        'Inspect Revenue vs Collections vs Expenses bar chart and Expense Breakdown donut.',
        'Use Today vs Yesterday, Compare Specific Days (any Day A vs Day B!), and 28-Day Heatmap.',
        'Tap ANY date on the heatmap or breakdown list to view trips & download a single-day PDF bill!',
      ],
      tipTa: 'இது "முடிந்த" (Completed) பயணங்களை மட்டுமே வருவாயாகக் கணக்கிடும் — உங்கள் துல்லியமான மாதாந்திர கணக்கிற்கு இதுவே சிறந்தது.',
      tipEn: 'Financial Reports count only Completed trips for accurate accounting profit.',
    ),
    _TutorialChapter(
      badge: '12 / 14',
      duration: '7:40 – 8:30',
      icon: Icons.insights_rounded,
      color: Color(0xFF7C3AED),
      titleTa: 'மேம்பட்ட பகுப்பாய்வு (Advanced Analytics)',
      titleEn: 'Advanced Analytics (All 6 Tabs)',
      stepsTa: [
        '"மேலும் → பகுப்பாய்வு" பக்கத்தில் மேலே தேதி வரம்பை (இன்று, இந்த வாரம், இந்த மாதம், 3/6 மாதம், விருப்பத் தேதி) மாற்றலாம்.',
        'கண்ணோட்டம் (Overview): 8 KPI அட்டைகள், 6 மாத வருவாய் vs செலவு, லாபப் போக்கு மற்றும் கி.மீ-க்கு வருவாய்/செலவு/லாபம்.',
        'ஒப்பீடு (Compare): எந்த இரு மாதங்களையும் (எ.கா: நவம்பர் vs டிசம்பர்) ஒப்பிட்டு சிறந்த மாதத்தைக் கண்டறியலாம்.',
        'நிறுவனங்கள் (Companies): எந்த நிறுவனம் அதிக பயணங்கள் மற்றும் அதிக வருவாய் (Company Revenue Share) தருகிறது என்பதைப் பார்க்கலாம்.',
        'செலவுகள், போக்குகள் & ஏற்றுமதி: டீசல்/கி.மீ, வார நாள் பணிச்சுமை, 28-நாள் வரைபடம் மற்றும் அனைத்து அறிக்கைகளையும் **PDF வடிவில்** பதிவிறக்கலாம்!',
      ],
      stepsEn: [
        'Use the top Date Range selector (Today, This Week, This Month, 3/6 Months, Custom).',
        'Overview: 8 KPI cards, 6-month Revenue vs Expenses, Profit Trend & Unit Economics.',
        'Compare: Compare any two months side by side to spot the better month.',
        'Companies: See Company Trip Frequency & Revenue Share donut + matrix.',
        'Expenses, Patterns & Export: Fuel cost/km, weekday activity & 4 downloadable PDF reports!',
      ],
      tipTa: 'நிறுவனப் பகுப்பாய்வு மூலம் அதிக லாபம் தரும் வாடிக்கையாளர்களை எளிதாக அடையாளம் காணலாம்.',
      tipEn: 'Use Company Revenue Share to identify high-value clients, not just high trip counts.',
    ),
    _TutorialChapter(
      badge: '13 / 14',
      duration: '8:30 – 8:55',
      icon: Icons.rate_review_rounded,
      color: Color(0xFFF59E0B),
      titleTa: 'கருத்து & மதிப்பாய்வு (Feedback & Reviews)',
      titleEn: 'Feedback, Star Ratings & Replies',
      stepsTa: [
        '"மேலும் → கருத்து & மதிப்பாய்வு" சென்று மதிப்பாய்வு, கருத்து, பரிந்துரை அல்லது பிழை புகாரைத் தேர்ந்தெடுக்கவும்.',
        '1 முதல் 5 நட்சத்திரம் வரை மதிப்பீடு வழங்கி, உங்கள் கருத்தை எழுதி "நிர்வாகிக்கு அனுப்பு" தட்டவும்.',
        'நிர்வாகி உங்கள் செய்தியைப் பார்த்து பதில் அனுப்பினால் கீழே உள்ள "எனது முந்தைய பதிவுகள்" பகுதியில் பச்சை நிறத்தில் "நிர்வாகி பதில்" தோன்றும்!',
      ],
      stepsEn: [
        'Open More → Feedback & Reviews and pick Review, Feedback, Suggestion, or Bug Report.',
        'Rate 1–5 stars, write your message, and tap Submit to Admin.',
        'When Admin replies, you\'ll see the green Admin Reply box inside My Submissions.',
      ],
      tipTa: 'உங்கள் ஒவ்வொரு ஆலோசனையும் TempoTrack ஆப்பை இன்னும் மேம்படுத்த உதவும்!',
      tipEn: 'Tap the refresh icon anytime to check for new Admin replies.',
    ),
    _TutorialChapter(
      badge: '14 / 14',
      duration: '8:55 – 9:15',
      icon: Icons.settings_rounded,
      color: Color(0xFF059669),
      titleTa: 'மொழி, இருண்ட நிலை & பாதுகாப்பு',
      titleEn: 'Language, Dark Mode & Safety',
      stepsTa: [
        '"மேலும்" பக்கத்தின் மேலே தமிழ் ↔ English மொழி மாற்றும் பொத்தான் உள்ளது — உங்கள் விருப்பம் தானாகச் சேமிக்கப்படும்.',
        'கண் வசதிக்காக "இருண்ட நிலை" (Dark Mode) மற்றும் வெளிச்ச நிலையை எப்போது வேண்டுமானாலும் மாற்றலாம்.',
        'ஒத்திசைக்கப்படாத பதிவுகள் இருக்கும்போது "வெளியேறு" தட்டினால், ஆப் உங்களை முன்கூட்டியே எச்சரிக்கும்!',
        'இந்த வழிகாட்டியை எப்போது வேண்டுமானாலும் "மேலும் → பயன்பாட்டு வழிகாட்டி" சென்று மீண்டும் பார்க்கலாம்.',
      ],
      stepsEn: [
        'Toggle English ↔ Tamil at the top of More — your choice persists automatically.',
        'Switch Dark Mode / Light Mode anytime for comfortable viewing.',
        'Sign Out warns you if any unsynced records are still waiting in the Outbox.',
        'Replay this guide anytime from More → App Guide.',
      ],
      tipTa: 'வாழ்த்துகள்! இப்போது TempoTrack ஆப்பைப் பயன்படுத்த நீங்கள் முழுமையாகத் தயார். பாதுகாப்பான பயணம் அமையட்டும்!',
      tipEn: 'You are all set to use TempoTrack! Have a safe and profitable journey.',
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentIndex < _chapters.length - 1) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onComplete();
    }
  }

  void _prev() {
    if (_currentIndex > 0) {
      _pageCtrl.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chapter = _chapters[_currentIndex];
    final progress = (_currentIndex + 1) / _chapters.length;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isFirstLogin,
        title: Text(
          isTamil ? 'பயன்பாட்டு வழிகாட்டி' : 'App Guide & Tutorial',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: widget.onComplete,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryBlue,
                backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.1),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text(
                widget.isFirstLogin
                    ? (isTamil ? 'தவிர்' : 'Skip')
                    : (isTamil ? 'மூடு' : 'Close'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Chapter Progress Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    chapter.badge,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: chapter.color),
                  ),
                  Text(
                    '⏱ ${chapter.duration}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.secondaryText),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: chapter.color.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation<Color>(chapter.color),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Swipeable Chapters
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: _chapters.length,
                onPageChanged: (idx) => setState(() => _currentIndex = idx),
                itemBuilder: (context, idx) {
                  final c = _chapters[idx];
                  final steps = isTamil ? c.stepsTa : c.stepsEn;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    children: [
                      // Visual Hero Icon Banner with Decorative Arrow Shapes
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [c.color.withValues(alpha: 0.92), const Color(0xFF0B1933)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: c.color.withValues(alpha: 0.3),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white30),
                              ),
                              child: Icon(c.icon, color: Colors.white, size: 32),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isTamil ? 'அத்தியாயம் ${idx + 1}' : 'CHAPTER ${idx + 1}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isTamil ? c.titleTa : c.titleEn,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Step-by-step Cards with Directional Arrows
                      ...steps.asMap().entries.map((entry) {
                        final sIdx = entry.key;
                        return Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: c.color.withValues(alpha: isDark ? 0.35 : 0.25),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.color.withValues(alpha: 0.16),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      '${sIdx + 1}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                        color: c.color,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      entry.value,
                                      style: const TextStyle(fontSize: 13.5, height: 1.45, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (sIdx < steps.length - 1)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Icon(Icons.arrow_downward_rounded, size: 18, color: c.color.withValues(alpha: 0.7)),
                              ),
                          ],
                        );
                      }),
                      const SizedBox(height: 16),

                      // Highlighted Tip Box
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: isDark ? 0.14 : 0.1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.lightbulb_rounded, color: Colors.amber, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isTamil ? c.tipTa : c.tipEn,
                                style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            // Bottom Navigation Bar (Skip / Previous / Next / Finish)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  if (_currentIndex > 0) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _prev,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: Text(isTamil ? 'முந்தையது' : 'Previous'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ] else if (widget.isFirstLogin) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: widget.onComplete,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.skip_next_rounded, size: 18),
                        label: Text(isTamil ? 'தவிர்' : 'Skip'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _next,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: chapter.color,
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: Icon(
                        _currentIndex == _chapters.length - 1
                            ? Icons.check_circle_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _currentIndex == _chapters.length - 1
                            ? (isTamil ? 'தொடங்குங்கள்!' : 'Finish & Start')
                            : (isTamil ? 'அடுத்தது' : 'Next'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
