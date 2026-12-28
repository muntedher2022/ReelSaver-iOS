import SwiftUI

/// Lightweight Arabic (RTL) & English (LTR) localization helper for instant in-app switching.
struct L10n {
    let isArabic: Bool

    init(language: AppLanguage) {
        switch language {
        case .arabic:
            self.isArabic = true
        case .english:
            self.isArabic = false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            self.isArabic = preferred.hasPrefix("ar")
        }
    }

    var layoutDirection: LayoutDirection { isArabic ? .rightToLeft : .leftToRight }

    // Navigation
    var appName: String { "ReelSaver" }
    var navHome: String { isArabic ? "الرئيسية" : "Home" }
    var navDownloads: String { isArabic ? "التنزيلات" : "Downloads" }
    var navSettings: String { isArabic ? "الإعدادات" : "Settings" }

    // Home
    var homeHeadline: String { isArabic ? "حفظ مقاطع الريلز والفيديو العامة" : "Save Public Reels & Videos" }
    var homeSubtitle: String {
        isArabic
            ? "الصق رابط HTTPS عام من فيسبوك أو تيك توك أو إنستغرام أو تويتر (X) أو بنترست أو يوتيوب لمعاينته وحفظه في الصور."
            : "Paste a public HTTPS link from Facebook, TikTok, Instagram, X (Twitter), Pinterest, or YouTube to preview and save to Photos."
    }
    var urlInputLabel: String { isArabic ? "رابط الفيديو" : "Video URL" }
    var urlInputPlaceholder: String {
        isArabic
            ? "الصق رابط فيسبوك، تيك توك، إنستغرام، X، بنترست أو يوتيوب"
            : "Paste Facebook, TikTok, Instagram, X, Pinterest, or YouTube link"
    }
    var actionPaste: String { isArabic ? "لصق" : "Paste" }
    var actionClear: String { isArabic ? "مسح" : "Clear" }
    var actionFetch: String { isArabic ? "جلب معلومات الفيديو" : "Fetch Video Info" }
    var actionDownload: String { isArabic ? "تنزيل وحفظ في الصور" : "Download & Save to Photos" }
    var actionCancel: String { isArabic ? "إلغاء" : "Cancel" }
    var actionPlay: String { isArabic ? "تشغيل" : "Play" }
    var actionShare: String { isArabic ? "مشاركة" : "Share" }
    var actionDelete: String { isArabic ? "حذف" : "Delete" }
    var actionClose: String { isArabic ? "إغلاق" : "Close" }

    var clipboardDetectedTitle: String { isArabic ? "تم اكتشاف رابط مدعوم في الحافظة" : "Supported link found in clipboard" }
    var clipboardPasteChip: String { isArabic ? "لصق الرابط" : "Paste link" }
    var selectQuality: String { isArabic ? "اختر الجودة" : "Select quality" }
    var noWatermarkBadge: String { isArabic ? "بدون علامة مائية" : "No Watermark" }
    var supportedPlatformsHint: String {
        isArabic
            ? "المنصات المدعومة عبر HTTPS: فيسبوك، تيك توك، إنستغرام، تويتر (X)، بنترست، يوتيوب"
            : "Allowed HTTPS platforms: Facebook, TikTok, Instagram, X/Twitter, Pinterest, YouTube"
    }
    var downloadStartedBanner: String { isArabic ? "بدأ التنزيل..." : "Download started..." }
    var savedToPhotosBanner: String { isArabic ? "تم حفظ الفيديو في تطبيق الصور" : "Video saved to Photos" }

    // Platforms
    func platformLabel(_ platform: Platform) -> String {
        switch platform {
        case .facebook: return isArabic ? "فيسبوك" : "Facebook"
        case .facebookReels: return isArabic ? "ريلز فيسبوك" : "Facebook Reels"
        case .tiktok: return isArabic ? "تيك توك" : "TikTok"
        case .instagram: return isArabic ? "إنستغرام" : "Instagram"
        case .twitter: return isArabic ? "تويتر / X" : "X / Twitter"
        case .pinterest: return isArabic ? "بنترست" : "Pinterest"
        case .youtube: return isArabic ? "يوتيوب" : "YouTube"
        }
    }

    // Downloads
    var downloadsTitle: String { isArabic ? "التنزيلات والسجل" : "Downloads & History" }
    var activeDownloadsSection: String { isArabic ? "التنزيلات الجارية" : "Active Downloads" }
    var savedVideosSection: String { isArabic ? "الفيديوهات المحفوظة" : "Saved Videos" }
    var downloadsEmptyTitle: String { isArabic ? "لا توجد فيديوهات محمّلة بعد" : "No downloaded videos yet" }
    var downloadsEmptySubtitle: String {
        isArabic
            ? "ستظهر الفيديوهات التي تحفظها هنا وفي تطبيق الصور (Photos) على آيفونك."
            : "Videos you save will appear here and in your iPhone Photos library."
    }
    func statusDownloading(_ pct: Int) -> String {
        isArabic ? "جارٍ التنزيل \(pct)%" : "Downloading \(pct)%"
    }
    var statusQueued: String { isArabic ? "في الانتظار..." : "Queued..." }
    var statusCompleted: String { isArabic ? "تم الحفظ في الصور" : "Saved to Photos" }
    var statusFailed: String { isArabic ? "فشل التنزيل" : "Download failed" }
    var statusCancelled: String { isArabic ? "تم الإلغاء" : "Cancelled" }

    // Settings
    var settingsTitle: String { isArabic ? "الإعدادات" : "Settings" }
    var settingsAppearance: String { isArabic ? "المظهر" : "Appearance" }
    var themeSystem: String { isArabic ? "النظام الافتراضي" : "System Default" }
    var themeLight: String { isArabic ? "فاتح" : "Light" }
    var themeDark: String { isArabic ? "داكن" : "Dark" }
    var settingsLanguage: String { isArabic ? "اللغة" : "Language" }
    var langSystem: String { isArabic ? "لغة النظام" : "System Default" }
    var langArabic: String { "العربية" }
    var langEnglish: String { "English" }
    var settingsDefaultQuality: String { isArabic ? "جودة التنزيل الافتراضية" : "Default Download Quality" }
    var qualityBest: String { isArabic ? "أعلى جودة متاحة" : "Best Available" }
    var quality1080: String { isArabic ? "عالية 1080p" : "HD 1080p" }
    var quality720: String { isArabic ? "جيدة 720p" : "HD 720p" }
    var quality480: String { isArabic ? "عادية 480p" : "SD 480p" }
    var settingsStorage: String { isArabic ? "التخزين والخصوصية" : "Storage & Privacy" }
    var clearCacheHistory: String { isArabic ? "مسح الذاكرة المؤقتة والسجل" : "Clear Cache & History" }
    var clearCacheSubtitle: String {
        isArabic
            ? "يحذف الملفات المؤقتة وسجل التطبيق مع الإبقاء على الفيديوهات المحفوظة في تطبيق الصور."
            : "Removes temporary files and in-app history while keeping videos saved in Photos."
    }
    var cacheClearedBanner: String { isArabic ? "تم مسح الذاكرة المؤقتة والسجل" : "Cache and history cleared" }
    var securityTitle: String { isArabic ? "الأمان والخصوصية" : "Security & Privacy" }
    var securityBody: String {
        isArabic
            ? "اتصال HTTPS / TLS 1.3 حصراً، حماية ضد SSRF وإعادة التوجيه غير الآمن، وحفظ مباشر في Photos بدون تتبع."
            : "Strict HTTPS / TLS 1.3 only, SSRF & redirect protection, direct Photos saving, and zero tracking."
    }

    // About
    var aboutTitle: String { isArabic ? "عن التطبيق" : "About the App" }
    var aboutDescription: String {
        isArabic
            ? "يتيح لك تطبيق ReelSaver معاينة وحفظ مقاطع الريلز والفيديو العامة من فيسبوك وتيك توك وإنستغرام وتويتر (X) وبنترست ويوتيوب بأمان ومباشرة في تطبيق الصور."
            : "ReelSaver lets you safely preview and save public videos and Reels from Facebook, TikTok, Instagram, X (Twitter), Pinterest, and YouTube directly to your Photos."
    }
    func aboutVersion(_ version: String) -> String {
        isArabic ? "الإصدار \(version)" : "Version \(version)"
    }
    var aboutDeveloperLabel: String { isArabic ? "المبرمج" : "Developer" }
    var aboutDeveloperName: String { isArabic ? "منتظر القطراني" : "Muntedher Al-Qatrani" }
    var aboutEmailLabel: String { isArabic ? "البريد الإلكتروني" : "Email" }
    var aboutEmailValue: String { "muntedher@gmail.com" }

    // Errors
    func errorMessage(_ error: AppError) -> String {
        switch error {
        case .invalidUrl:
            return isArabic
                ? "يرجى إدخال رابط HTTPS عام وصحيح من فيسبوك أو تيك توك أو إنستغرام أو تويتر (X) أو بنترست أو يوتيوب."
                : "Please enter a valid public HTTPS link from Facebook, TikTok, Instagram, X, Pinterest, or YouTube."
        case .insecureScheme:
            return isArabic ? "يُسمح بروابط HTTPS الآمنة فقط." : "Only secure HTTPS links are allowed."
        case .untrustedHost:
            return isArabic ? "هذا النطاق غير مدعوم أو محظور لأسباب أمنية." : "This domain is not supported or blocked for security reasons."
        case .privateVideo:
            return isArabic ? "يبدو أن هذا الفيديو خاص أو محذوف أو يتطلب تسجيل الدخول." : "This video appears to be private, deleted, or requires login."
        case .rateLimited:
            return isArabic ? "طلبات كثيرة جداً حالياً. يرجى الانتظار قليلاً ثم المحاولة مجدداً." : "Too many requests right now. Please wait a moment and try again."
        case .networkError:
            return isArabic ? "خطأ في الاتصال بالشبكة. تحقق من الإنترنت وحاول مجدداً." : "Network connection error. Please check your internet and try again."
        case .streamUnavailable:
            return isArabic ? "تعذّر العثور على رابط فيديو عام مباشر في هذه الصفحة." : "Unable to find a direct public video stream on this page."
        case .storageError:
            return isArabic ? "تعذّر حفظ الفيديو على الجهاز." : "Unable to save video on device."
        case .photosPermissionDenied:
            return isArabic ? "يرجى السماح بصلاحية إضافة الصور من إعدادات الآيفون لحفظ الفيديو في المعرض." : "Please allow Photos add permission in iPhone Settings to save videos."
        case .unknown:
            return isArabic ? "حدث خطأ غير متوقع أثناء معالجة الفيديو." : "Something went wrong while processing this video."
        }
    }
}
