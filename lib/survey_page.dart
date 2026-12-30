import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'finance/finance_common.dart';
import 'finance/savings_common.dart' show configFor;
import 'mamash_db.dart';
import 'flight_web_page.dart';

class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key});

  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

enum _QType { rating, choice, text }

class _SurveyQuestion {
  final String title;
  final _QType type;
  final List<String>? options;
  const _SurveyQuestion(this.title, this.type, {this.options});
}

class _SurveyPageState extends State<SurveyPage> {
  static const Color _bgDark = Color(0xFF121212);
  static const Color _cardDark = Color(0xFF1E1E1E);
  static const Color _accentGreen = Color(0xFF1DBF8A);

  int _currentStep = 0;
  bool _submitting = false;
  bool _checking = true;
  bool _alreadyDone = false;
  static const String _surveyId = 'feedback-1';

  final List<_SurveyQuestion> _questions = const [
    _SurveyQuestion('How would you rate your experience?', _QType.rating),
    _SurveyQuestion(
      'What did you like most?',
      _QType.choice,
      options: ['Ease of use', 'Customer support', 'Pricing', 'Speed'],
    ),
    _SurveyQuestion(
      'How likely are you to recommend Mamash Pay?',
      _QType.choice,
      options: ['Very likely', 'Likely', 'Not sure', 'Unlikely'],
    ),
    _SurveyQuestion('Any additional feedback?', _QType.text),
  ];

  int get _totalSteps => _questions.length;

  // answers[stepIndex] = int (rating) | String (choice) | String (text)
  final Map<int, dynamic> _answers = {};

  final TextEditingController _feedbackController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _checkDone();
  }

  Future<void> _checkDone() async {
    try {
      final uid = MamashDb.uid;
      if (uid != null) {
        final r = await Supabase.instance.client
            .from('survey_responses')
            .select('id')
            .eq('user_id', uid)
            .eq('survey_id', _surveyId)
            .limit(1);
        _alreadyDone = (r as List).isNotEmpty;
      }
    } catch (_) {}
    if (mounted) setState(() => _checking = false);
  }

  bool get _stepAnswered {
    final q = _questions[_currentStep];
    if (q.type == _QType.text) return true;
    final a = _answers[_currentStep];
    return a != null && '$a'.isNotEmpty && a != 0;
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  void _goNext() async {
    if (!_stepAnswered) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please choose an answer')));
      return;
    }
    if (_currentStep < _totalSteps - 1) {
      setState(() => _currentStep++);
    } else {
      await _submitSurvey();
    }
  }

  Future<void> _submitSurvey() async {
    setState(() => _submitting = true);
    try {
      final cfg = await financeCountry();
      final r = await Supabase.instance.client.rpc('submit_survey', params: {
        'p_survey': _surveyId,
        'p_answers': _answers.map((k, v) => MapEntry(k.toString(), v)),
        'p_currency': cfg.currencyCode,
      });
      if (mounted && r is Map) {
        final amt = (r['reward'] as num?) ?? 0;
        final sym = configFor('${r['currency']}').symbol;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(amt > 0
              ? 'Thank you! $sym${money(amt)} has been added to your wallet.'
              : 'Thank you for your feedback!'),
        ));
      }

      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Submission failed. Check your connection.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _paidSurveysCard(),
            if (_checking)
              const Expanded(child: Center(child: CircularProgressIndicator(color: _accentGreen)))
            else if (_alreadyDone)
              const Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: _accentGreen, size: 56),
                        SizedBox(height: 14),
                        Text('You have completed this survey',
                            style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                        SizedBox(height: 8),
                        Text('Thank you! We will let you know when a new one is ready.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54, fontSize: 13.5, height: 1.4)),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              _buildProgressBar(),
              Expanded(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _buildQuestionCard(),
                  ),
                ),
              ),
              _buildNextButton(),
            ],
          ],
        ),
      ),
    );
  }

  // TheoremReach survey wall. Public API key only; rewards come back through the
  // theoremreach-callback Edge Function and are credited server-side.
  static const String _trApiKey = '4521aa618d8f7a1520634c60ceff';

  void _openPaidSurveys() {
    final uid = MamashDb.uid;
    if (uid == null || uid.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please sign in again to take paid surveys')));
      return;
    }
    final url = Uri.https('theoremreach.com', '/respondent_entry/direct', {
      'api_key': _trApiKey,
      'user_id': uid,
      'transaction_id': 'mp-${DateTime.now().millisecondsSinceEpoch}',
    }).toString();
    Navigator.push(context, MaterialPageRoute(builder: (_) => FlightWebPage(url: url, title: 'Paid surveys', allowBrowser: false)));
  }

  Widget _paidSurveysCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _openPaidSurveys,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _cardDark,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _accentGreen.withValues(alpha: 0.6)),
          ),
          child: const Row(
            children: [
              Icon(Icons.paid, color: _accentGreen, size: 30),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Paid surveys',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text('Answer surveys and get money in your wallet',
                        style: TextStyle(color: Colors.white54, fontSize: 12.5)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const Text(
            'Customer Feedback Survey',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar() {
    final progress = (_currentStep + 1) / _totalSteps;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Question ${_currentStep + 1} of $_totalSteps',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFF2A2A2A),
              valueColor: const AlwaysStoppedAnimation<Color>(_accentGreen),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildQuestionCard() {
    final q = _questions[_currentStep];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q.title,
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          if (q.type == _QType.rating) _buildRating(),
          if (q.type == _QType.choice) ...q.options!.expand((o) => _choiceTile(o)),
          if (q.type == _QType.text) _buildTextField(),
        ],
      ),
    );
  }

  Widget _buildRating() {
    final current = (_answers[_currentStep] ?? 0) as int;
    return Row(
      children: List.generate(5, (i) {
        return IconButton(
          onPressed: () => setState(() => _answers[_currentStep] = i + 1),
          icon: Icon(
            i < current ? Icons.star : Icons.star_border,
            color: Colors.amber,
            size: 28,
          ),
        );
      }),
    );
  }

  Widget _buildTextField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF262626),
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        controller: _feedbackController,
        maxLines: 3,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: const InputDecoration(
          hintText: 'Tell us more...',
          hintStyle: TextStyle(color: Colors.white38),
          border: InputBorder.none,
        ),
        onChanged: (val) => _answers[_currentStep] = val,
      ),
    );
  }

  List<Widget> _choiceTile(String label) {
    final bool selected = _answers[_currentStep] == label;
    return [
      InkWell(
        onTap: () => setState(() => _answers[_currentStep] = label),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? _accentGreen.withValues(alpha: 0.12) : const Color(0xFF262626),
            borderRadius: BorderRadius.circular(10),
            border: selected ? Border.all(color: _accentGreen) : null,
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? _accentGreen : Colors.white38,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: selected ? _accentGreen : Colors.white70, fontSize: 13)),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildNextButton() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _submitting ? null : _goNext,
          style: ElevatedButton.styleFrom(
            backgroundColor: _accentGreen,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
          child: _submitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                )
              : Text(
                  _currentStep < _totalSteps - 1 ? 'Next' : 'Submit',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
        ),
      ),
    );
  }
}
