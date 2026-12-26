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

  static const _types = <Map<String, String>>[
    {'id': 'review', 'en': 'Review', 'ta': 'மதிப்பாய்வு'},
    {'id': 'feedback', 'en': 'Feedback', 'ta': 'கருத்து'},
    {'id': 'suggestion', 'en': 'Suggestion', 'ta': 'பரிந்துரை'},
    {'id': 'bug', 'en': 'Bug Report', 'ta': 'பிழை புகார்'},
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

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;

    return Scaffold(
      appBar: AppBar(
        title: Text(isTamil ? 'கருத்து & மதிப்பாய்வு' : 'Feedback & Reviews'),
        actions: [
          IconButton(
            tooltip: isTamil ? 'புதுப்பி' : 'Refresh',
            onPressed: _loadHistory,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTamil ? 'நிர்வாகிக்கு அனுப்பு' : 'Send to Admin',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _types
                          .map(
                            (t) => ChoiceChip(
                              label: Text(isTamil ? t['ta']! : t['en']!),
                              selected: _selectedType == t['id'],
                              onSelected: (_) => setState(() => _selectedType = t['id']!),
                            ),
                          )
                          .toList(),
                    ),
                    if (_selectedType != 'bug') ...[
                      const SizedBox(height: 14),
                      Text(
                        isTamil ? 'உங்கள் மதிப்பீடு ($_rating / 5)' : 'Your Rating ($_rating / 5)',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: List.generate(5, (idx) {
                          final starValue = idx + 1;
                          return IconButton(
                            onPressed: () => setState(() => _rating = starValue),
                            icon: Icon(
                              starValue <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                              color: Colors.amber,
                              size: 32,
                            ),
                          );
                        }),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _subjectCtrl,
                      decoration: InputDecoration(
                        labelText: isTamil ? 'தலைப்பு (விருப்பம்)' : 'Subject (optional)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _messageCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: isTamil ? 'உங்கள் கருத்து / செய்தி *' : 'Your Message *',
                        alignLabelWithHint: true,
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
                      child: ElevatedButton.icon(
                        onPressed: _submitting ? null : () => _submit(isTamil),
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          _submitting
                              ? (isTamil ? 'அனுப்புகிறது...' : 'Sending...')
                              : (isTamil ? 'கருத்து அனுப்பு' : 'Submit to Admin'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isTamil ? 'எனது முந்தைய பதிவுகள் (${_history.length})' : 'My Submissions (${_history.length})',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (_loadingHistory)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_historyError != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_historyError!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ),
            )
          else if (_history.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  isTamil ? 'இன்னும் எந்த கருத்தும் அனுப்பப்படவில்லை.' : 'No feedback submitted yet.',
                  style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
                ),
              ),
            )
          else
            ..._history.map((item) {
              final status = (item['status'] ?? 'open').toString();
              final rating = item['rating'] as int?;
              final type = (item['feedback_type'] ?? 'feedback').toString();
              final subject = (item['subject'] ?? '').toString();
              final reply = (item['admin_reply'] ?? '').toString();

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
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
                              color: AppColors.primaryBlue.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              type.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (rating != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
                                Text(
                                  '$rating/5',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _statusColor(status).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: _statusColor(status),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (subject.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(subject, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      ],
                      const SizedBox(height: 4),
                      Text((item['message'] ?? '').toString(), style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      Text(
                        _formatDateTime(item['created_at']?.toString()),
                        style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                      ),
                      if (reply.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isTamil ? 'நிர்வாகி பதில்:' : 'Admin Reply:',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.success,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(reply, style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
