import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();

  String _selectedType = 'review';
  int _rating = 5;
  bool _submitting = false;
  bool _loadingHistory = false;
  String? _historyError;
  List<Map<String, dynamic>> _history = const [];

  static const _types = <({String id, String en, String ta, IconData icon, Color color})>[
    (id: 'review', en: 'Review', ta: 'மதிப்பாய்வு', icon: Icons.star_rounded, color: Color(0xFFF59E0B)),
    (id: 'feedback', en: 'Feedback', ta: 'கருத்து', icon: Icons.chat_bubble_rounded, color: Color(0xFF2563EB)),
    (id: 'suggestion', en: 'Suggestion', ta: 'பரிந்துரை', icon: Icons.lightbulb_rounded, color: Color(0xFF0891B2)),
    (id: 'bug', en: 'Bug Report', ta: 'பிழை புகார்', icon: Icons.bug_report_rounded, color: Color(0xFFDC2626)),
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  String _ratingLabel(int r, bool isTamil) => switch (r) {
        1 => isTamil ? 'மிகவும் மோசம்' : 'Poor',
        2 => isTamil ? 'சராசரி கீழ்' : 'Fair',
        3 => isTamil ? 'நல்லது' : 'Good',
        4 => isTamil ? 'மிக நல்லது' : 'Very Good',
        _ => isTamil ? 'சிறப்பானது!' : 'Excellent!',
      };

  Future<void> _loadHistory() async {
    if (!ApiClient.isConfigured || !ApiClient.isAuthenticated) {
      setState(() {
        _historyError = 'Sign in with FastAPI backend to load feedback history.';
      });
      return;
    }
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final rows = await ApiClient.fetchMyFeedback();
      if (!mounted) return;
      setState(() {
        _history = rows;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyError = ApiClient.extractError(e);
        _loadingHistory = false;
      });
    }
  }

  Future<void> _submit(bool isTamil) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!ApiClient.isConfigured || !ApiClient.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text(
            isTamil
                ? 'கருத்து அனுப்ப FastAPI சர்வரில் உள்நுழையவும்.'
                : 'Connect to the FastAPI backend to send feedback.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await ApiClient.submitFeedback(
        feedbackType: _selectedType,
        rating: _selectedType == 'bug' ? null : _rating,
        subject: _subjectCtrl.text,
        message: _messageCtrl.text,
      );
      _subjectCtrl.clear();
      _messageCtrl.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            isTamil
                ? 'உங்கள் கருத்து நிர்வாகிக்கு அனுப்பப்பட்டது!'
                : 'Your feedback has been sent to Admin!',
          ),
        ),
      );
      await _loadHistory();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text(ApiClient.extractError(e)),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatDateTime(String? raw) {
    if (raw == null || raw.isEmpty) return '-';
    final d = DateTime.tryParse(raw)?.toLocal();
    if (d == null) return raw;
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final suffix = d.hour < 12 ? 'AM' : 'PM';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} • $hour12:$min $suffix';
  }

  Color _statusColor(String status) => switch (status) {
        'resolved' => AppColors.success,
        'reviewed' => AppColors.primaryBlue,
        _ => AppColors.warning,
      };

  String _statusLabel(String status, bool isTamil) => switch (status) {
        'resolved' => isTamil ? 'தீர்க்கப்பட்டது' : 'RESOLVED',
        'reviewed' => isTamil ? 'பார்க்கப்பட்டது' : 'REVIEWED',
        _ => isTamil ? 'திறந்துள்ளது' : 'OPEN',
      };

  String _typeLabel(String type, bool isTamil) {
    for (final t in _types) {
      if (t.id == type) return isTamil ? t.ta : t.en;
    }
    return type.toUpperCase();
  }

  Color _typeColor(String type) {
    for (final t in _types) {
      if (t.id == type) return t.color;
    }
    return AppColors.primaryBlue;
  }

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isTamil ? 'கருத்து & மதிப்பாய்வு' : 'Feedback & Reviews',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: isTamil ? 'புதுப்பி' : 'Refresh',
            onPressed: _loadHistory,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // Gradient Hero Header Banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF071A3D), Color(0xFF1D4ED8), Color(0xFF0891B2)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.rate_review_rounded, color: Colors.amberAccent, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTamil ? 'உங்கள் கருத்தைப் பகிரவும்' : 'Share Your Feedback',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isTamil
                            ? 'உங்கள் மதிப்பீடு மற்றும் கருத்துகள் நிர்வாகிக்கு நேரடியாகச் செல்லும்'
                            : 'Send ratings, ideas & issues directly to Admin',
                        style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Form Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTamil ? 'வகையைத் தேர்ந்தெடுக்கவும்' : 'Select Category',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),

                    // Clean Aligned 2x2 Category Grid
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 3.1,
                      children: _types.map((t) {
                        final selected = _selectedType == t.id;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _selectedType = t.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: selected
                                  ? t.color.withValues(alpha: isDark ? 0.25 : 0.14)
                                  : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC)),
                              border: Border.all(
                                color: selected ? t.color : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(t.icon, size: 17, color: selected ? t.color : AppColors.secondaryText),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    isTamil ? t.ta : t.en,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                      color: selected
                                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                          : AppColors.secondaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    if (_selectedType != 'bug') ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: isDark ? 0.1 : 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${_ratingLabel(_rating, isTamil)}  ($_rating / 5)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.amberAccent : const Color(0xFFB45309),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: List.generate(5, (idx) {
                                final starValue = idx + 1;
                                final active = starValue <= _rating;
                                return IconButton(
                                  onPressed: () => setState(() => _rating = starValue),
                                  icon: Icon(
                                    active ? Icons.star_rounded : Icons.star_outline_rounded,
                                    color: active ? Colors.amber : Colors.grey.withValues(alpha: 0.55),
                                    size: 36,
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _subjectCtrl,
                      decoration: InputDecoration(
                        labelText: isTamil ? 'தலைப்பு (விருப்பம்)' : 'Subject (optional)',
                        prefixIcon: const Icon(Icons.title_rounded, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _messageCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: isTamil ? 'உங்கள் கருத்து / செய்தி *' : 'Your Message *',
                        hintText: isTamil
                            ? 'உங்கள் அனுபவம் அல்லது ஆலோசனையை எழுதுங்கள்...'
                            : 'Write your experience, suggestion, or issue...',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) {
                        if ((v ?? '').trim().length < 5) {
                          return isTamil
                              ? 'குறைந்தது 5 எழுத்துகள் உள்ளிடவும்.'
                              : 'Please enter at least 5 characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _submitting ? null : () => _submit(isTamil),
                        style: ElevatedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          _submitting
                              ? (isTamil ? 'அனுப்புகிறது...' : 'Sending...')
                              : (isTamil ? 'நிர்வாகிக்கு அனுப்பு' : 'Submit to Admin'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 22),
          Row(
            children: [
              const Icon(Icons.history_rounded, size: 18, color: AppColors.primaryBlue),
              const SizedBox(width: 6),
              Text(
                isTamil ? 'எனது முந்தைய பதிவுகள்' : 'My Submissions',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_history.length}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_loadingHistory)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_historyError != null)
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _historyError!,
                        style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_history.isEmpty)
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                child: Column(
                  children: [
                    Icon(Icons.inbox_rounded, size: 40, color: AppColors.secondaryText.withValues(alpha: 0.5)),
                    const SizedBox(height: 8),
                    Text(
                      isTamil ? 'இன்னும் எந்த கருத்தும் அனுப்பப்படவில்லை.' : 'No feedback submitted yet.',
                      style: const TextStyle(color: AppColors.secondaryText, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._history.map((item) {
              final status = (item['status'] ?? 'open').toString();
              final statusCol = _statusColor(status);
              final rating = item['rating'] as int?;
              final type = (item['feedback_type'] ?? 'feedback').toString();
              final typeCol = _typeColor(type);
              final subject = (item['subject'] ?? '').toString();
              final reply = (item['admin_reply'] ?? '').toString();

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 4.5, color: statusCol),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: typeCol.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _typeLabel(type, isTamil),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: typeCol,
                                        ),
                                      ),
                                    ),
                                    if (rating != null) ...[
                                      const SizedBox(width: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: List.generate(
                                          5,
                                          (i) => Icon(
                                            i < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                            size: 13.5,
                                            color: i < rating ? Colors.amber : Colors.grey.withValues(alpha: 0.4),
                                          ),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusCol.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _statusLabel(status, isTamil),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: statusCol,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (subject.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    subject,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  (item['message'] ?? '').toString(),
                                  style: const TextStyle(fontSize: 13, height: 1.4),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.schedule_rounded, size: 12, color: AppColors.secondaryText),
                                    const SizedBox(width: 4),
                                    Text(
                                      _formatDateTime(item['created_at']?.toString()),
                                      style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                                    ),
                                  ],
                                ),
                                if (reply.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(11),
                                    decoration: BoxDecoration(
                                      color: AppColors.success.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.admin_panel_settings_rounded, size: 14, color: AppColors.success),
                                            const SizedBox(width: 5),
                                            Text(
                                              isTamil ? 'நிர்வாகி பதில்' : 'Admin Reply',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.success,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(reply, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
