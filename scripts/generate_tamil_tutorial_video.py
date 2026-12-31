"""
TempoTrack — Automated Tamil Tutorial Video Generator (₹0, HD 1280x720 MP4)

Generates a smooth, detailed ~8-9 minute MP4 video with:
  - Natural Microsoft Neural Tamil voiceover (ta-IN-ValluvarNeural / ta-IN-PallaviNeural)
  - Crisp TempoTrack-branded HD slides with glowing arrows, numbered badges, shapes & phone frames
  - Optional REAL app screenshots: drop PNG/JPG files into scripts/tutorial_screenshots/
    named 01_register.png .. 14_settings.png and they will automatically appear inside the phone!
  - Smooth fade transitions between all 14 chapters

Usage (PowerShell):
  & "d:\\VsCode\\Projects\\Tempo Track\\backend\\.venv\\Scripts\\python.exe" "d:\\VsCode\\Projects\\Tempo Track\\scripts\\generate_tamil_tutorial_video.py"

Output:
  d:\\VsCode\\Projects\\Tempo Track\\scripts\\output\\tempotrack_tamil_guide.mp4
"""

from __future__ import annotations

import asyncio
import math
import os
from pathlib import Path
from typing import List, Optional, Tuple

import edge_tts
from moviepy import AudioFileClip, ImageClip, concatenate_videoclips
from moviepy.video.fx import FadeIn, FadeOut
from PIL import Image, ImageDraw, ImageFont


def _apply_fade(clip, d: float = 0.45):
    return clip.with_effects([FadeIn(d), FadeOut(d)])


def _set_audio(clip, audio):
    return clip.with_audio(audio)


MOVIEPY_V2 = True

# =============================================================================
# CONFIGURATION
# =============================================================================
VOICE = "ta-IN-PallaviNeural"  # Female Tamil neural voice (natural & clear)
VOICE_RATE = "-4%"              # Slightly relaxed, crystal-clear pace for drivers
WIDTH, HEIGHT = 1280, 720
FPS = 12                        # Smooth slide transitions, fast rendering

ROOT_DIR = Path(__file__).resolve().parent.parent
SCRIPT_DIR = Path(__file__).resolve().parent
SHOTS_DIR = SCRIPT_DIR / "tutorial_screenshots"
TEMP_DIR = SCRIPT_DIR / "_temp_build"
OUT_DIR = SCRIPT_DIR / "output"
OUT_VIDEO = OUT_DIR / "tempotrack_tamil_guide.mp4"
LOGO_PATH = ROOT_DIR / "mobile_app" / "assets" / "images" / "tempotrack_logo.png"

# Colors
NAVY = (7, 19, 39)
BLUE = (29, 78, 216)
CYAN = (6, 182, 212)
WHITE = (255, 255, 255)
MUTED = (191, 219, 254)
DARK_CARD = (15, 29, 56)
AMBER = (245, 158, 11)
GREEN = (16, 185, 129)
RED = (239, 68, 68)
PURPLE = (124, 58, 237)

# =============================================================================
# FONT LOADER (Built-in Windows Tamil font — zero missing boxes!)
# =============================================================================
def _find_font(bold: bool = False) -> Optional[str]:
    candidates = (
        [
            r"C:\Windows\Fonts\NirmalaB.ttf",
            r"C:\Windows\Fonts\lathab.ttf",
            r"C:\Windows\Fonts\Nirmala.ttf",
            r"C:\Windows\Fonts\Nirmala.ttc",
        ]
        if bold
        else [
            r"C:\Windows\Fonts\Nirmala.ttf",
            r"C:\Windows\Fonts\Nirmala.ttc",
            r"C:\Windows\Fonts\latha.ttf",
        ]
    )
    for p in candidates:
        if os.path.exists(p):
            return p
    return None


FONT_REG_PATH = _find_font(bold=False)
FONT_BOLD_PATH = _find_font(bold=True) or FONT_REG_PATH


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    path = FONT_BOLD_PATH if bold else FONT_REG_PATH
    if path:
        try:
            return ImageFont.truetype(path, size=size)
        except Exception:
            pass
    return ImageFont.load_default()


# =============================================================================
# 14 DETAILED TAMIL CHAPTERS (~8–9 MINUTES TOTAL)
# =============================================================================
CHAPTERS: List[dict] = [
    {
        "id": "01_register",
        "accent": BLUE,
        "badge": "அத்தியாயம் 1 / 14",
        "title": "வரவேற்பு & புதிய கணக்கு பதிவு",
        "subtitle": "TempoTrack — Register & 6-Digit Email OTP",
        "bullets": [
            "1. ஆப்பைத் திறந்து Sign Up பொத்தானைத் தட்டவும்",
            "2. பெயர், சரியான Gmail, போன் எண், கடவுச்சொல் உள்ளிடவும்",
            "3. Gmail இன்பாக்ஸ் / Spam-இல் வரும் 6 இலக்க OTP பெறவும்",
            "4. Verify OTP தட்டினால் கணக்கு உடனே செயல்படும்",
        ],
        "narration": (
            "வணக்கம் ஓட்டுநர் நண்பர்களே! TempoTrack ஆப்பை ஆரம்பம் முதல் கடைசி வரை முழுமையாகப் பயன்படுத்துவது எப்படி என்பதை இந்த வீடியோவில் மிகத் தெளிவாகப் பார்ப்போம். "
            "முதலில் ஆப்பைத் திறந்தவுடன் Sign Up என்ற பொத்தானைத் தட்டவும். "
            "அதில் உங்கள் முழுப் பெயர், சரியான Gmail முகவரி, தொலைபேசி எண் மற்றும் பாதுகாப்பான கடவுச்சொல்லை உள்ளிடவும். "
            "உடனே உங்கள் Gmail இன்பாக்ஸுக்கு 6 இலக்க OTP எண் அனுப்பப்படும். இன்பாக்ஸில் தெரியவில்லையென்றால் Spam கோப்புறையை ஒரு முறை பார்க்கவும். "
            "அந்த 6 இலக்க OTP எண்ணை உள்ளிட்டு Verify OTP தட்டினால் உங்கள் ஓட்டுநர் கணக்கு உடனே தயாராகிவிடும்."
        ),
    },
    {
        "id": "02_login",
        "accent": CYAN,
        "badge": "அத்தியாயம் 2 / 14",
        "title": "உள்நுழைவு & கடவுச்சொல் மீட்டெடுப்பு",
        "subtitle": "Sign In & Forgot Password",
        "bullets": [
            "1. ஒவ்வொரு நாளும் Gmail மற்றும் கடவுச்சொல் மட்டும் போதும்",
            "2. சாதாரண உள்நுழைவுக்கு OTP தேவையில்லை",
            "3. கடவுச்சொல் மறந்தால் Forgot Password தட்டவும்",
            "4. OTP மூலம் புதிய கடவுச்சொல் அமைக்கலாம்",
        ],
        "narration": (
            "ஒரு முறை உங்கள் Gmail-ஐ சரிபார்த்த பிறகு, அடுத்தடுத்த நாட்களில் உள்நுழைய OTP தேவையில்லை. "
            "Sign In திரையில் உங்கள் Gmail முகவரி மற்றும் கடவுச்சொல் உள்ளிட்டால் உடனே உள்ளே செல்லலாம். "
            "ஒருவேளை கடவுச்சொல்லை மறந்துவிட்டால், கீழே உள்ள Forgot Password என்ற இணைப்பைத் தட்டவும். "
            "உங்கள் Gmail-க்கு வரும் 6 இலக்க OTP எண்ணைக் கொண்டு புதிய கடவுச்சொல்லைப் பாதுகாப்பாக அமைத்துக் கொள்ளலாம். "
            "உள்நுழைந்தவுடன் உங்கள் பழைய பயணங்கள் மற்றும் கணக்கு விவரங்கள் PostgreSQL கிளவுட்டிலிருந்து தானாகவே உங்கள் போனில் வந்துவிடும்."
        ),
    },
    {
        "id": "03_home",
        "accent": (37, 99, 235),
        "badge": "அத்தியாயம் 3 / 14",
        "title": "முகப்புத் திரை (Home Dashboard)",
        "subtitle": "Live Revenue, Distance & Quick Actions",
        "bullets": [
            "1. மேலே உங்கள் பெயர் வாழ்த்து & Online / Offline நிலை",
            "2. நீல அட்டை: இன்றைய மொத்த வருவாய் & வசூல்",
            "3. இன்றைய பயணங்கள், தூரம் (கி.மீ) & நிலுவைத் தொகை",
            "4. கீழே கடைசி 4 சமீபத்திய பயணங்கள் தேதியுடன்",
        ],
        "narration": (
            "உள்நுழைந்தவுடன் நீங்கள் பார்ப்பதுதான் முகப்புத் திரை. "
            "மேலே உங்கள் பெயருடன் அழகான வாழ்த்து மற்றும் ஆன்லைன் அல்லது ஆஃப்லைன் குறியீடு இருக்கும். "
            "அதற்குக் கீழே உள்ள நீலப் பெட்டியில் இன்றைய மொத்த வருவாய் மற்றும் இன்று வசூலான தொகை உடனுக்குடன் காட்டப்படும். "
            "அதன் கீழே உள்ள சிறிய அட்டைகளில் இன்றைய பயணங்களின் எண்ணிக்கை, மொத்த தூரம், நிலுவைத் தொகை மற்றும் புதிய பயணம் சேர்க்கும் குறுக்குவழி உள்ளன. "
            "கீழே ஸ்க்ரோல் செய்தால் உங்கள் சமீபத்திய நான்கு பயணங்களைத் தேதியுடன் உடனே பார்க்கலாம்."
        ),
    },
    {
        "id": "04_add_trip",
        "accent": GREEN,
        "badge": "அத்தியாயம் 4 / 14",
        "title": "புதிய பயணம் — 5 எளிய படிகள்",
        "subtitle": "Add Trip: Info, Pickup, Drop, Goods & Fare",
        "bullets": [
            "படி 1: தேதி & பயண வகை தேர்வு",
            "படி 2: Pickup — நிறுவனம் தேர்ந்தெடுத்தால் 4 விவரமும் தானாக நிரம்பும்",
            "படி 3: Destination — வேறு எந்த வகையையும் தேர்வு செய்யலாம்",
            "படி 4: சரக்குகள் (+ சேர் மூலம் பல பொருட்கள்)",
            "படி 5: தூரம், வாடகை, கூடுதல் கட்டணம் -> சேமி!",
        ],
        "narration": (
            "இப்போது ஆப்பின் மிக முக்கியமான புதிய பயணம் பக்கத்தை விரிவாகப் பார்ப்போம். "
            "கீழ் பட்டியில் உள்ள புதிய பயணம் பொத்தானைத் தட்டினால் ஐந்து எளிய படிகள் வரும். "
            "படி ஒன்று பயண விவரம்: பயண தேதியையும், தொழில்துறை சரக்கு, வீடு மாற்றம், மரச்சாமான்கள் போன்ற பயண வகையையும் தேர்ந்தெடுக்கவும். "
            "படி இரண்டு ஏற்றுமிடம்: தொழிற்சாலை, வீடு, கடை அல்லது கிடங்கு என்ற சரியான வகையைத் தட்டவும். "
            "நீங்கள் ஏற்கனவே சேமித்த நிறுவனத்தைத் தேர்ந்தெடுத்தால் பெயர், முகவரி, தொடர்பு நபர் மற்றும் போன் எண் ஆகிய நான்கும் தானாகவே நிரம்பிவிடும். "
            "படி மூன்று இறக்குமிடம்: ஏற்றுமிடத்திலிருந்து சுயாதீனமாக வேறு எந்த இட வகையையும் தேர்ந்தெடுக்கலாம். உதாரணமாக நிறுவனத்திலிருந்து வீட்டிற்கு. "
            "படி நான்கு சரக்குகள்: பொருள் பெயர், அளவு, அலகு ஆகியவற்றை உள்ளிடவும். ஒன்றுக்கு மேற்பட்ட பொருட்கள் இருந்தால் சேர் பொத்தானைத் தட்டி எத்தனை பொருட்கள் வேண்டுமானாலும் சேர்க்கலாம். "
            "படி ஐந்து தூரம் மற்றும் வாடகை: தூரம், பயண நிலை, அடிப்படை வாடகை மற்றும் கூடுதல் கட்டணம் உள்ளிட்டால் மொத்த வருவாய் கீழே தானாகவே கணக்கிடப்படும். கடைசியாக பயணம் சேமி பொத்தானைத் தட்டவும்."
        ),
    },
    {
        "id": "05_planned_reminder",
        "accent": AMBER,
        "badge": "அத்தியாயம் 5 / 14",
        "title": "திட்டமிட்ட பயணம் & 1-மணி நேர நினைவூட்டல்",
        "subtitle": "Planned Trip Alert Banner & Quick Start",
        "bullets": [
            "1. பயண நிலையை 'திட்டமிடப்பட்டது' (Planned) என மாற்றவும்",
            "2. உடனே 'திட்டமிட்ட நேரம்' மஞ்சள் பெட்டி தோன்றும்",
            "3. 1 மணி நேரத்திற்கு முன்பு முகப்புத் திரையில் அலர்ட் பேனர்!",
            "4. 'தொடங்கு' தட்டினால் உடனே நடைபெறுகிறது நிலைக்கு மாறும்",
        ],
        "narration": (
            "நாளை அல்லது வரும் நாட்களுக்கு ஒரு பயணம் உறுதியாகியிருந்தால், அதை முன்கூட்டியே சேர்க்கலாம். "
            "புதிய பயணம் பக்கத்தில் பயண நிலையை திட்டமிடப்பட்டது என்று மாற்றினால், உடனே திட்டமிட்ட நேரம் என்ற மஞ்சள் பெட்டி தோன்றும். "
            "அதில் பயணம் தொடங்கும் நேரத்தைத் தேர்ந்தெடுத்து சேமிக்கவும். "
            "பயணம் தொடங்குவதற்கு சரியாக ஒரு மணி நேரத்திற்கு முன்பு முகப்புத் திரையில் மஞ்சள் நிற நினைவூட்டல் பேனரும் அலர்ட் செய்தியும் வரும். "
            "அதில் உள்ள தொடங்கு பொத்தானைத் தட்டினால் பயணம் உடனே நடைபெறுகிறது நிலைக்கு மாறிவிடும்."
        ),
    },
    {
        "id": "06_trips",
        "accent": BLUE,
        "badge": "அத்தியாயம் 6 / 14",
        "title": "பயணங்கள் பக்கம் (Trips)",
        "subtitle": "Sorted Newest First, Search, Filters & Details",
        "bullets": [
            "1. கடைசியாகச் சேர்த்த பயணம் எப்போதும் முதலில் இருக்கும்",
            "2. நிறுவனம், சரக்கு, பயண எண் மூலம் உடனே தேடலாம்",
            "3. அனைத்தும் / திட்டமிடப்பட்டது / நடைபெறுகிறது / முடிந்தது",
            "4. பயணத்தைத் தட்டினால் தேதி, சரக்கு & கட்டண வரலாறு",
        ],
        "narration": (
            "பயணங்கள் பக்கத்தில் உங்கள் எல்லா பயணங்களும் புதியதிலிருந்து பழைய வரிசையில் இருக்கும். "
            "நீங்கள் கடைசியாகச் சேர்த்த பயணம் எப்போதும் முதலில் தோன்றும். "
            "மேலே உள்ள தேடல் பெட்டியில் நிறுவனப் பெயர், சரக்குப் பெயர் அல்லது பயண எண்ணை டைப் செய்து உடனே தேடலாம். "
            "ஒவ்வொரு அட்டையிலும் தேதி, பாதை, தூரம் மற்றும் நிலுவைத் தொகை தெளிவாகக் காட்டப்படும். "
            "எந்தப் பயணத்தையும் தட்டினால் அதன் முழு விவரம், சரக்குகள், பெற்ற தொகை, நிலுவை மற்றும் கட்டண வரலாறு அனைத்தும் தெரியும்."
        ),
    },
    {
        "id": "07_companies_bill",
        "accent": CYAN,
        "badge": "அத்தியாயம் 7 / 14",
        "title": "நிறுவனங்கள் & PDF பில் உருவாக்கி",
        "subtitle": "Auto-Fill Directory & 1-Month Custom PDF Invoice",
        "bullets": [
            "1. மேலும் -> நிறுவனங்கள் சென்று ஒரு முறை சேமிக்கவும்",
            "2. புதிய பயணம் பக்கத்தில் தானாக நிரம்பும்",
            "3. ஒவ்வொரு நிறுவனத்திற்கும் உண்மையான நிலுவைத் தொகை",
            "4. தட்டி 1 மாதத்திற்குள் தேதி தேர்வு செய்து PDF பில் பதிவிறக்கம்!",
        ],
        "narration": (
            "மேலும் சென்று நிறுவனங்கள் பக்கத்தைத் திறக்கவும். பிளஸ் பொத்தானைத் தட்டி ஒரு நிறுவனத்தின் பெயர், தொடர்பு நபர், தொலைபேசி எண் மற்றும் முகவரியை ஒரு முறை சேமித்தால் போதும். "
            "இனி புதிய பயணம் சேர்க்கும்போது அந்த நிறுவனத்தைத் தேர்ந்தெடுத்தால் எல்லா விவரங்களும் தானாகவே நிரம்பும். "
            "ஒவ்வொரு நிறுவன அட்டையிலும் அந்த நிறுவனத்தின் உண்மையான நிலுவைத் தொகை காட்டப்படும். "
            "மேலும் எந்த நிறுவனத்தையும் தட்டினால், ஒரு மாதத்திற்குள் விருப்பத் தேதியைத் தேர்வு செய்து அழகான PDF பில்லை உருவாக்கலாம். "
            "அதைப் பதிவிறக்கி WhatsApp அல்லது மின்னஞ்சல் வழியாக நிறுவனத்திற்கு நேரடியாக அனுப்பலாம்."
        ),
    },
    {
        "id": "08_payments",
        "accent": GREEN,
        "badge": "அத்தியாயம் 8 / 14",
        "title": "கட்டணங்கள் (Payments)",
        "subtitle": "Record Cash, UPI or Bank Transfer Safely",
        "bullets": [
            "1. மேலும் -> கட்டணங்கள் -> பதிவு (+) தட்டவும்",
            "2. நிலுவை உள்ள பயணத்தைத் தேர்ந்தெடுக்கவும்",
            "3. பகுதி அல்லது முழுத் தொகையை Cash / UPI / Bank எனப் பதிவு செய்க",
            "4. அதிகத் தொகை தவறாகப் பதிவு செய்ய ஆப் அனுமதிக்காது",
        ],
        "narration": (
            "ஒரு நிறுவனமோ வாடிக்கையாளரோ பணம் கொடுத்தவுடன், மேலும் சென்று கட்டணங்கள் பக்கத்தைத் திறக்கவும். "
            "பதிவு பொத்தானைத் தட்டி, நிலுவை உள்ள பயணத்தைத் தேர்ந்தெடுக்கவும். "
            "பெற்ற தொகையை உள்ளிட்டு ரொக்கம், UPI அல்லது வங்கி பரிமாற்றம் என்ற முறையைத் தேர்ந்தெடுத்து சேமிக்கவும். "
            "பகுதித் தொகையாகவும் முழுத் தொகையாகவும் பதிவு செய்யலாம். "
            "மீதி நிலுவைத் தொகைக்கு அதிகமான தொகையைத் தவறாக உள்ளிடாமல் ஆப் தானாகவே தடுத்து பாதுகாக்கும்."
        ),
    },
    {
        "id": "09_diesel_expenses",
        "accent": RED,
        "badge": "அத்தியாயம் 9 / 14",
        "title": "டீசல் கொள்முதல் & செலவுகள் (மிக முக்கியம்)",
        "subtitle": "Diesel Purchases & Vehicle Maintenance Expenses",
        "bullets": [
            "1. டீசல்: பங்க் பெயர், லிட்டர், 1 லிட்டர் விலை, ஓடோமீட்டர்",
            "2. மொத்த டீசல் தொகை தானாகக் கணக்கிடப்படும்",
            "3. செலவு: சர்வீசிங், ஆயில், டயர், பழுது, காப்பீடு, சுங்கம்",
            "4. அனைத்தும் தேதியுடன் நிகர லாபத்தில் கழிக்கப்படும்!",
        ],
        "narration": (
            "இது உங்கள் லாபத்தைத் துல்லியமாக அறிய மிக முக்கியமான பகுதி. "
            "கீழ் பட்டியில் உள்ள செலவுகள் பொத்தானைத் தட்டினால் மேலே டீசல் மற்றும் செலவு என இரண்டு பொத்தான்கள் இருக்கும். "
            "டீசல் போடும்போது டீசல் பொத்தானைத் தட்டி பங்க் பெயர், எத்தனை லிட்டர், ஒரு லிட்டர் விலை மற்றும் விருப்பமானால் ஓடோமீட்டர் அளவை உள்ளிடவும். "
            "மொத்தத் தொகை தானாகவே கணக்கிடப்படும். "
            "மற்ற வாகன செலவுகளுக்கு செலவு பொத்தானைத் தட்டி, சர்வீசிங், இன்ஜின் ஆயில், டயர் மாற்றம், பழுது நீக்கம், காப்பீடு அல்லது சுங்கக் கட்டணம் போன்ற வகையைத் தேர்ந்தெடுத்து சேமிக்கவும். "
            "இந்த டீசல் மற்றும் செலவுகள் அனைத்தும் தேதியுடன் சேமிக்கப்பட்டு உங்கள் நிகர லாபக் கணக்கிலிருந்து சரியாகக் கழிக்கப்படும்."
        ),
    },
    {
        "id": "10_offline_sync",
        "accent": PURPLE,
        "badge": "அத்தியாயம் 10 / 14",
        "title": "ஆஃப்லைன் பயன்பாடு & ஒத்திசைவு மையம்",
        "subtitle": "Works Without Internet + Outbox + JSON Backup",
        "bullets": [
            "1. இன்டர்நெட் இல்லாவிட்டாலும் பயணம்/செலவு பதிவு செய்யலாம்",
            "2. அனைத்தும் போனிலேயே Outbox வரிசையில் பாதுகாப்பாக இருக்கும்",
            "3. நெட் வந்தவுடன் தானாக PostgreSQL கிளவுட்டில் சேரும்",
            "4. Sync Center-இல் JSON காப்புப்பிரதி (Backup) எடுக்கலாம்",
        ],
        "narration": (
            "சாலையில் செல்லும்போது இன்டர்நெட் இல்லாவிட்டாலும் கொஞ்சமும் கவலைப்பட வேண்டாம். "
            "TempoTrack ஆஃப்லைனிலும் முழுமையாக இயங்கும். "
            "நீங்கள் சேர்க்கும் ஒவ்வொரு பயணமும், கட்டணமும், டீசல் மற்றும் செலவு பதிவும் முதலில் உங்கள் போனிலேயே பாதுகாப்பாகச் சேமிக்கப்பட்டு Outbox வரிசையில் காத்திருக்கும். "
            "இன்டர்நெட் திரும்பியவுடன் அவை தானாகவே PostgreSQL கிளவுட்டிற்கு ஒத்திசைக்கப்படும். "
            "அல்லது மேலும் சென்று ஒத்திசைவு மையம் திறந்து இப்போது ஒத்திசை பொத்தானையும் தட்டலாம். "
            "கூடுதல் பாதுகாப்பாக காப்புப்பிரதி JSON எடு பொத்தானையும் பயன்படுத்தலாம். போனை மாற்றும் முன் 0 பதிவுகள் காத்திருக்கின்றன என்பதை உறுதிசெய்யுங்கள்."
        ),
    },
    {
        "id": "11_financial_reports",
        "accent": (29, 78, 216),
        "badge": "அத்தியாயம் 11 / 14",
        "title": "நிதி அறிக்கைகள் (முழு விவரம்)",
        "subtitle": "P&L, Charts, Compare Days & Daily Bill PDF",
        "bullets": [
            "1. மேலே < > மூலம் எந்த மாதக் கணக்கையும் பார்க்கலாம்",
            "2. நிகர லாபம் = வருவாய் − மொத்த செலவுகள் (Margin %)",
            "3. இன்று vs நேற்று & குறிப்பிட்ட 2 நாட்கள் ஒப்பீடு",
            "4. 28-நாள் வரைபடத்தில் தேதி தட்டி Daily Bill PDF!",
        ],
        "narration": (
            "இப்போது நிதி அறிக்கைகள் பக்கத்தை மிகவும் விரிவாகப் பார்ப்போம். "
            "மேலே உள்ள இடது வலது அம்புக்குறிகள் மூலம் எந்த மாதத்தின் கணக்கையும் பார்க்கலாம். "
            "பெரிய வண்ண அட்டையில் உங்கள் நிகர லாபமும் லாப சதவீதமும் காட்டப்படும். அதாவது முடிந்த பயண வருவாயிலிருந்து மொத்த செலவுகள் கழிக்கப்பட்ட தொகை. "
            "கீழே வசூல் விகிதம், வண்ண KPI அட்டைகள், வருவாய் vs வசூல் vs செலவு பார் வரைபடம் மற்றும் செலவுப் பங்கீடு வட்ட வரைபடம் உள்ளன. "
            "அதற்குக் கீழே நாள் வாரியான ஒப்பீடு, இன்று vs நேற்று, மேலும் எந்த இரண்டு தேதிகளையும் தேர்வு செய்து ஒப்பிடும் வசதி உள்ளது. "
            "மிகவும் பயனுள்ள அம்சம்: 28 நாள் பயண வரைபடத்தில் எந்தத் தேதியைத் தட்டினாலும் அன்றைய எல்லா பயணங்களும் செலவுகளும் தோன்றும். அங்கேயே அந்த ஒரு நாளுக்கான பில்லையும் PDF வடிவில் பதிவிறக்கலாம்."
        ),
    },
    {
        "id": "12_analytics",
        "accent": PURPLE,
        "badge": "அத்தியாயம் 12 / 14",
        "title": "மேம்பட்ட பகுப்பாய்வு (6 பிரிவுகள்)",
        "subtitle": "Overview, Compare, Companies, Expenses, Patterns & PDF",
        "bullets": [
            "1. கண்ணோட்டம்: 8 KPI அட்டைகள் & 6 மாதப் போக்கு",
            "2. ஒப்பீடு: எந்த 2 மாதங்களையும் ஒப்பிடலாம்",
            "3. நிறுவனங்கள்: Trip Frequency & Revenue Share",
            "4. செலவுகள், போக்குகள் & 4 PDF அறிக்கை பதிவிறக்கம்!",
        ],
        "narration": (
            "மேம்பட்ட பகுப்பாய்வு பக்கம் உங்கள் வணிகத்தைப் புரிந்துகொள்ள மிக உதவியாக இருக்கும். "
            "மேலே உள்ள தேதி வரம்பில் இன்று, இந்த வாரம், இந்த மாதம், கடந்த மூன்று மாதங்கள் அல்லது விருப்பத் தேதியைத் தேர்ந்தெடுக்கலாம். "
            "முதல் பிரிவான கண்ணோட்டத்தில் எட்டு வண்ண KPI அட்டைகள், ஆறு மாத வருவாய் மற்றும் செலவு வரைபடங்கள், கி.மீ-க்கு வருவாய் மற்றும் லாபக் கணக்கு உள்ளன. "
            "ஒப்பீடு பிரிவில் எந்த இரண்டு மாதங்களையும் அருகருகே ஒப்பிட்டு சிறந்த மாதத்தை அறியலாம். "
            "நிறுவனங்கள் பிரிவில் எந்த நிறுவனம் அதிகப் பயணங்கள் மற்றும் அதிக வருவாய் பங்கு தருகிறது என்பதை வட்ட வரைபடத்தில் தெளிவாகப் பார்க்கலாம். "
            "செலவுகள் மற்றும் போக்குகள் பிரிவுகளில் வார நாள் பணிச்சுமை, தூரப் பங்கீடு, எரிபொருள் செலவு ஆகியவற்றைக் காணலாம். "
            "கடைசி ஏற்றுமதி பிரிவில் அனைத்து அறிக்கைகளையும் நேரடியாக PDF வடிவில் பதிவிறக்கலாம்."
        ),
    },
    {
        "id": "13_feedback",
        "accent": AMBER,
        "badge": "அத்தியாயம் 13 / 14",
        "title": "கருத்து & மதிப்பாய்வு (Feedback)",
        "subtitle": "1–5 Star Ratings & Direct Admin Replies",
        "bullets": [
            "1. மதிப்பாய்வு, கருத்து, பரிந்துரை, பிழை புகார் தேர்வு",
            "2. 1 முதல் 5 நட்சத்திரம் வரை மதிப்பீடு வழங்கவும்",
            "3. உங்கள் செய்தி நேரடியாக Admin டாஷ்போர்டுக்குச் செல்லும்",
            "4. Admin பதிலை அங்கேயே பச்சைப் பெட்டியில் காணலாம்!",
        ],
        "narration": (
            "ஆப்பில் ஏதேனும் கருத்து, ஆலோசனை அல்லது சிக்கல் இருந்தால் மேலும் சென்று கருத்து மற்றும் மதிப்பாய்வு பக்கத்தைத் திறக்கவும். "
            "மதிப்பாய்வு, கருத்து, பரிந்துரை அல்லது பிழை புகார் என்ற வகையைத் தேர்ந்தெடுத்து, ஒன்று முதல் ஐந்து நட்சத்திரம் வரை மதிப்பீடு வழங்கலாம். "
            "உங்கள் செய்தியை எழுதி அனுப்பினால் அது உடனே நிர்வாகிக்குச் செல்லும். "
            "நிர்வாகி பதில் அனுப்பியதும் கீழே உள்ள எனது முந்தைய பதிவுகள் பகுதியில் பச்சை நிறத்தில் நிர்வாகி பதில் தோன்றும்."
        ),
    },
    {
        "id": "14_settings_end",
        "accent": GREEN,
        "badge": "அத்தியாயம் 14 / 14",
        "title": "மொழி, இருண்ட நிலை & பாதுகாப்பு",
        "subtitle": "Tamil/English Toggle, Dark Mode & App Guide",
        "bullets": [
            "1. தமிழ் <-> English மொழி மாற்றம் (தானாகச் சேமிக்கும்)",
            "2. இருண்ட நிலை (Dark Mode) & வெளிச்ச நிலை",
            "3. ஒத்திசைக்கப்படாத பதிவு இருந்தால் Logout எச்சரிக்கை",
            "4. மீண்டும் பார்க்க: மேலும் -> பயன்பாட்டு வழிகாட்டி!",
        ],
        "narration": (
            "கடைசியாக மேலும் பக்கத்தில் மேலே உள்ள பொத்தான் மூலம் எப்போது வேண்டுமானாலும் தமிழ் அல்லது ஆங்கில மொழிக்கு மாற்றலாம். "
            "கண் வசதிக்காக இருண்ட நிலையையும் மாற்றிக்கொள்ளலாம். "
            "ஒத்திசைக்கப்படாத பதிவுகள் இருக்கும்போது நீங்கள் வெளியேற முயன்றால் ஆப் உங்களை முன்கூட்டியே எச்சரித்து உங்கள் தரவுகளைப் பாதுகாக்கும். "
            "இந்த வழிகாட்டியை எப்போது வேண்டுமானாலும் மேலும் சென்று பயன்பாட்டு வழிகாட்டி மூலமாக மீண்டும் பார்க்கலாம். "
            "வாழ்த்துகள்! இப்போது TempoTrack ஆப்பைப் பயன்படுத்த நீங்கள் முழுமையாகத் தயார். பாதுகாப்பான மற்றும் லாபகரமான பயணம் அமையட்டும்."
        ),
    },
]


# =============================================================================
# SLIDE RENDERER (HD 1280x720 with arrows, shapes, logo & phone frame)
# =============================================================================
def _draw_gradient(size: Tuple[int, int], c1, c2) -> Image.Image:
    w, h = size
    base = Image.new("RGB", (w, h), c1)
    draw = ImageDraw.Draw(base)
    for y in range(h):
        t = y / max(1, h - 1)
        r = int(c1[0] * (1 - t) + c2[0] * t)
        g = int(c1[1] * (1 - t) + c2[1] * t)
        b = int(c1[2] * (1 - t) + c2[2] * t)
        draw.line([(0, y), (w, y)], fill=(r, g, b))
    return base


def _wrap_text(draw: ImageDraw.ImageDraw, text: str, fnt, max_width: int) -> List[str]:
    words = text.split()
    lines: List[str] = []
    cur = ""
    for w in words:
        trial = f"{cur} {w}".strip()
        bbox = draw.textbbox((0, 0), trial, font=fnt)
        if bbox[2] - bbox[0] <= max_width or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def _draw_arrow(draw: ImageDraw.ImageDraw, x1: int, y1: int, x2: int, y2: int, color, width: int = 5):
    draw.line([(x1, y1), (x2, y2)], fill=color, width=width)
    angle = math.atan2(y2 - y1, x2 - x1)
    head = 16
    p1 = (x2 - head * math.cos(angle - 0.5), y2 - head * math.sin(angle - 0.5))
    p2 = (x2 - head * math.cos(angle + 0.5), y2 - head * math.sin(angle + 0.5))
    draw.polygon([(x2, y2), p1, p2], fill=color)


def _find_screenshot(chapter_id: str) -> Optional[Path]:
    if not SHOTS_DIR.exists():
        return None
    for ext in (".png", ".jpg", ".jpeg", ".webp"):
        p = SHOTS_DIR / f"{chapter_id}{ext}"
        if p.exists():
            return p
    return None


def render_slide(idx: int, ch: dict, out_path: Path) -> None:
    accent = ch["accent"]
    img = _draw_gradient((WIDTH, HEIGHT), NAVY, (13, 33, 73)).convert("RGBA")
    overlay = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)

    # Decorative geometric glow shapes
    od.ellipse((860, -140, 1420, 420), fill=(accent[0], accent[1], accent[2], 55))
    od.ellipse((-120, 420, 420, 960), fill=(CYAN[0], CYAN[1], CYAN[2], 32))
    od.rounded_rectangle((820, 560, 900, 640), radius=18, outline=(255, 255, 255, 38), width=3)
    img = Image.alpha_composite(img, overlay).convert("RGB")
    draw = ImageDraw.Draw(img)

    # Top brand header + logo
    if LOGO_PATH.exists():
        try:
            logo = Image.open(LOGO_PATH).convert("RGBA").resize((52, 52), Image.Resampling.LANCZOS)
            mask = Image.new("L", (52, 52), 0)
            ImageDraw.Draw(mask).rounded_rectangle((0, 0, 52, 52), radius=12, fill=255)
            img.paste(logo, (48, 32), mask)
        except Exception:
            pass
    draw.text((112, 34), "TempoTrack", font=font(26, bold=True), fill=WHITE)
    draw.text((112, 66), "தமிழ் பயிற்சி வழிகாட்டி • Full Driver Guide", font=font(14), fill=MUTED)

    # Chapter badge pill
    draw.rounded_rectangle((48, 114, 286, 152), radius=18, fill=accent)
    draw.text((66, 121), ch["badge"], font=font(18, bold=True), fill=WHITE)

    # Main title & subtitle
    title_lines = _wrap_text(draw, ch["title"], font(34, bold=True), 740)
    ty = 172
    for line in title_lines[:2]:
        draw.text((48, ty), line, font=font(34, bold=True), fill=WHITE)
        ty += 46
    draw.text((48, ty + 2), ch["subtitle"], font=font(18), fill=MUTED)

    # Bullet step cards with glowing accent dots
    by = ty + 52
    for b_idx, bullet in enumerate(ch["bullets"]):
        draw.rounded_rectangle((48, by, 790, by + 62), radius=14, fill=DARK_CARD, outline=accent, width=2)
        draw.ellipse((64, by + 16, 94, by + 46), fill=accent)
        draw.text((73, by + 19), str(b_idx + 1), font=font(17, bold=True), fill=WHITE)
        lines = _wrap_text(draw, bullet.split(". ", 1)[-1] if ". " in bullet[:4] else bullet, font(19), 665)
        draw.text((110, by + 18 if len(lines) == 1 else by + 8), lines[0], font=font(19), fill=WHITE)
        if len(lines) > 1:
            draw.text((110, by + 33), lines[1], font=font(16), fill=MUTED)
        by += 76

    # Bold directional arrow pointing toward the phone mockup!
    _draw_arrow(draw, 804, 360, 868, 360, AMBER, width=7)

    # Right-side Phone Mockup Frame
    px1, py1, px2, py2 = 880, 62, 1222, 650
    draw.rounded_rectangle((px1, py1, px2, py2), radius=36, fill=(10, 18, 34), outline=CYAN, width=4)
    # Notch bar
    draw.rounded_rectangle((px1 + 115, py1 + 12, px2 - 115, py1 + 22), radius=6, fill=(30, 41, 59))

    shot_path = _find_screenshot(ch["id"])
    screen_box = (px1 + 16, py1 + 36, px2 - 16, py2 - 22)
    sw, sh = screen_box[2] - screen_box[0], screen_box[3] - screen_box[1]
    if shot_path:
        try:
            shot = Image.open(shot_path).convert("RGB")
            shot.thumbnail((sw, sh), Image.Resampling.LANCZOS)
            ox = screen_box[0] + (sw - shot.width) // 2
            oy = screen_box[1] + (sh - shot.height) // 2
            img.paste(shot, (ox, oy))
        except Exception:
            shot_path = None

    if not shot_path:
        # Clean stylized TempoTrack visual mockup card inside the phone
        draw.rounded_rectangle(screen_box, radius=20, fill=(17, 30, 58))
        draw.rounded_rectangle((screen_box[0] + 18, screen_box[1] + 24, screen_box[2] - 18, screen_box[1] + 140), radius=18, fill=accent)
        draw.text((screen_box[0] + 36, screen_box[1] + 46), "TempoTrack", font=font(24, bold=True), fill=WHITE)
        draw.text((screen_box[0] + 36, screen_box[1] + 84), ch["badge"], font=font(16), fill=MUTED)

        cy = screen_box[1] + 170
        for step_i in range(min(4, len(ch["bullets"]))):
            draw.rounded_rectangle(
                (screen_box[0] + 18, cy, screen_box[2] - 18, cy + 62),
                radius=14,
                fill=(26, 44, 82),
                outline=(accent[0], accent[1], accent[2]),
                width=2,
            )
            draw.ellipse((screen_box[0] + 32, cy + 17, screen_box[0] + 60, cy + 45), fill=AMBER if step_i == 0 else accent)
            draw.rounded_rectangle((screen_box[0] + 74, cy + 20, screen_box[2] - 42, cy + 32), radius=5, fill=(148, 163, 184))
            draw.rounded_rectangle((screen_box[0] + 74, cy + 39, screen_box[2] - 88, cy + 49), radius=5, fill=(71, 85, 105))
            cy += 78

        draw.rounded_rectangle((screen_box[0] + 44, screen_box[3] - 66, screen_box[2] - 44, screen_box[3] - 20), radius=20, fill=GREEN)
        draw.text((screen_box[0] + 92, screen_box[3] - 56), "READY", font=font(18, bold=True), fill=WHITE)

    # Bottom progress bar
    prog = (idx + 1) / len(CHAPTERS)
    draw.rectangle((0, HEIGHT - 10, WIDTH, HEIGHT), fill=(20, 34, 62))
    draw.rectangle((0, HEIGHT - 10, int(WIDTH * prog), HEIGHT), fill=CYAN)

    img.save(out_path, format="PNG")


async def generate_audio(text: str, out_mp3: Path, max_retries: int = 5) -> None:
    """Generates Tamil neural TTS with automatic resume and retry on WebSocket drops."""
    if out_mp3.exists() and out_mp3.stat().st_size > 2048:
        print(f"    (reusing cached audio: {out_mp3.name})")
        return

    # Split long narrations into smaller chunks so edge-tts never hits close code 1006
    sentences = [s.strip() for s in text.replace(". ", ".\n").split("\n") if s.strip()]
    chunks: List[str] = []
    buf = ""
    for s in sentences:
        if len(buf) + len(s) > 280 and buf:
            chunks.append(buf.strip())
            buf = s
        else:
            buf = f"{buf} {s}".strip()
    if buf:
        chunks.append(buf.strip())

    part_files: List[Path] = []
    for p_idx, chunk in enumerate(chunks):
        part_mp3 = out_mp3.with_name(f"{out_mp3.stem}_part{p_idx}.mp3")
        part_files.append(part_mp3)
        if part_mp3.exists() and part_mp3.stat().st_size > 1024:
            continue

        last_err: Optional[Exception] = None
        for attempt in range(1, max_retries + 1):
            try:
                communicate = edge_tts.Communicate(text=chunk, voice=VOICE, rate=VOICE_RATE)
                await communicate.save(str(part_mp3))
                if part_mp3.exists() and part_mp3.stat().st_size > 1024:
                    last_err = None
                    break
            except Exception as exc:
                last_err = exc
                print(f"    retry {attempt}/{max_retries} for {out_mp3.name} part {p_idx + 1}: {type(exc).__name__}")
                await asyncio.sleep(1.5 * attempt)
        if last_err is not None:
            raise last_err

    # Concatenate MP3 frames directly (safe for identical CBR edge-tts streams)
    with open(out_mp3, "wb") as out_f:
        for pf in part_files:
            out_f.write(pf.read_bytes())


async def main() -> None:
    TEMP_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    SHOTS_DIR.mkdir(parents=True, exist_ok=True)

    print(f"Building {len(CHAPTERS)} Tamil tutorial chapters using voice: {VOICE}")
    clips = []
    audio_clips = []

    for idx, ch in enumerate(CHAPTERS):
        slide_png = TEMP_DIR / f"{ch['id']}.png"
        audio_mp3 = TEMP_DIR / f"{ch['id']}.mp3"

        print(f"  [{idx + 1}/{len(CHAPTERS)}] Generating slide & Tamil audio: {ch['id']}...")
        render_slide(idx, ch, slide_png)
        await generate_audio(ch["narration"], audio_mp3)

        aud = AudioFileClip(str(audio_mp3))
        audio_clips.append(aud)
        duration = aud.duration + 0.7  # Slight natural pause between chapters
        clip = ImageClip(str(slide_png)).with_duration(duration) if MOVIEPY_V2 else ImageClip(str(slide_png)).set_duration(duration)
        clip = _set_audio(clip, aud)
        clip = _apply_fade(clip, 0.45)
        clips.append(clip)

    print("Merging all chapters into final MP4...")
    final = concatenate_videoclips(clips, method="compose")
    final.write_videofile(
        str(OUT_VIDEO),
        fps=FPS,
        codec="libx264",
        audio_codec="aac",
        threads=4,
    )

    for c in clips:
        c.close()
    for a in audio_clips:
        a.close()
    final.close()

    size_mb = OUT_VIDEO.stat().st_size / (1024 * 1024)
    print(f"\nDONE! Saved: {OUT_VIDEO} ({size_mb:.1f} MB)")


if __name__ == "__main__":
    asyncio.run(main())
