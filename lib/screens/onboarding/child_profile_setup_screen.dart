import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import 'trigger_onboarding_screen.dart';

class ChildProfileSetupScreen extends StatefulWidget {
  final bool editMode;

  const ChildProfileSetupScreen({super.key, this.editMode = false});

  @override
  State<ChildProfileSetupScreen> createState() => _ChildProfileSetupScreenState();
}

class _ChildProfileSetupScreenState extends State<ChildProfileSetupScreen> {
  static const _diagnosisOptions = [
    'Autism Spectrum Disorder',
    'ADHD',
    'Sensory Processing Disorder',
    'Anxiety',
    'Other',
  ];
  static const _gradeOptions = [
    'Preschool',
    'Kindergarten',
    '1st Grade',
    '2nd Grade',
    '3rd Grade',
    '4th Grade',
    '5th Grade',
    '6th Grade',
    '7th Grade',
    '8th Grade',
    '9th Grade',
    '10th Grade',
    '11th Grade',
    '12th Grade',
    'Other',
  ];

  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _dobController = TextEditingController();
  final _diagnosisController = TextEditingController();
  final _schoolController = TextEditingController();
  final _gradeController = TextEditingController();
  final _homeroomController = TextEditingController();
  final _therapistController = TextEditingController();
  final _careNotesController = TextEditingController();

  bool _saving = false;
  String? _saveError;
  String? _diagnosisOption;
  String? _gradeOption;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileState>().child;
    if (widget.editMode) {
      _nameController.text = profile.name;
      _ageController.text = profile.age.toString();
      _dobController.text = profile.dob;
      if (_diagnosisOptions.contains(profile.diagnosis)) {
        _diagnosisOption = profile.diagnosis;
      } else if (profile.diagnosis.isNotEmpty) {
        _diagnosisOption = 'Other';
        _diagnosisController.text = profile.diagnosis;
      }
      _schoolController.text = profile.school;
      if (_gradeOptions.contains(profile.grade)) {
        _gradeOption = profile.grade;
      } else if (profile.grade.isNotEmpty) {
        _gradeOption = 'Other';
        _gradeController.text = profile.grade;
      }
      _homeroomController.text = profile.homeroom;
      _therapistController.text = profile.therapist;
      _careNotesController.text = profile.careNotes;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _dobController.dispose();
    _diagnosisController.dispose();
    _schoolController.dispose();
    _gradeController.dispose();
    _homeroomController.dispose();
    _therapistController.dispose();
    _careNotesController.dispose();
    super.dispose();
  }

  bool get _canSave {
    final age = int.tryParse(_ageController.text.trim());
    return _nameController.text.trim().isNotEmpty && age != null && age >= 0 && age <= 18;
  }

  DateTime? _parseDateOfBirth(String value) {
    for (final format in [DateFormat.yMMMd(), DateFormat('M/d/yyyy'), DateFormat('yyyy-MM-dd')]) {
      try {
        return format.parseStrict(value);
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  Future<void> _selectDateOfBirth() async {
    final now = DateTime.now();
    final earliestDate = DateTime(1900);
    var initialDate = _parseDateOfBirth(_dobController.text) ?? DateTime(now.year - 8, now.month, now.day);
    if (initialDate.isAfter(now)) initialDate = now;
    if (initialDate.isBefore(earliestDate)) initialDate = earliestDate;

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: earliestDate,
      lastDate: now,
      helpText: 'Select child’s date of birth',
    );
    if (selectedDate == null || !mounted) return;

    final today = DateTime.now();
    var age = today.year - selectedDate.year;
    if (today.month < selectedDate.month ||
        (today.month == selectedDate.month && today.day < selectedDate.day)) {
      age--;
    }

    setState(() {
      _dobController.text = DateFormat.yMMMd().format(selectedDate);
      _ageController.text = age.toString();
      _saveError = null;
    });
  }

  Future<void> _save() async {
    final profile = context.read<ProfileState>();
    final name = _nameController.text.trim();
    final diagnosis = _diagnosisController.text.trim();
    final school = _schoolController.text.trim();
    if (!_canSave) {
      setState(() {
        _saveError = 'Enter the child’s name and a valid age from 0 to 18 to continue.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final age = int.tryParse(_ageController.text.trim()) ?? profile.child.age;
      await profile.setChildProfile(
        name: name,
        age: age,
        dob: _dobController.text.trim(),
        diagnosis: diagnosis,
        school: school,
        grade: _gradeController.text.trim(),
        homeroom: _homeroomController.text.trim(),
        therapist: _therapistController.text.trim(),
        careNotes: _careNotesController.text.trim(),
        knownTriggers: widget.editMode ? profile.child.knownTriggers : const [],
      );

      if (!mounted) return;
      if (widget.editMode) {
        Navigator.of(context).pop();
        return;
      }

      final triggersComplete = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const TriggerOnboardingScreen()),
      );
      if (!mounted) return;
      if (triggersComplete == true) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Could not save the profile. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileState>().child;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editMode ? 'Edit child profile' : 'Child profile'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            children: [
              Text(
                widget.editMode
                    ? 'Update the child profile for ${profile.name}.'
                    : 'Tell us about the child this app is supporting.',
                style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 12),
                InlineNotice(message: _saveError!, kind: NoticeKind.error),
              ],
              const SizedBox(height: 20),
              AppTextField(
                controller: _nameController,
                label: 'Child name',
                hint: 'Enter the child\'s name',
                prefixIcon: Icons.person_outline,
                enabled: !_saving,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _ageController,
                label: 'Age',
                hint: 'Enter age or choose a date of birth',
                keyboardType: TextInputType.number,
                prefixIcon: Icons.cake_outlined,
                enabled: !_saving,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 2,
              ),
              const SizedBox(height: 16),
              const Text(
                'Date of birth (optional)',
                style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _dobController,
                readOnly: true,
                enabled: !_saving,
                onTap: _selectDateOfBirth,
                decoration: InputDecoration(
                  hintText: 'Choose a date',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: IconButton(
                    tooltip: 'Choose date of birth',
                    onPressed: _saving ? null : _selectDateOfBirth,
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _diagnosisOption,
                decoration: const InputDecoration(
                  labelText: 'Diagnosis (optional)',
                  prefixIcon: Icon(Icons.medical_information_outlined),
                ),
                items: [
                  for (final option in _diagnosisOptions)
                    DropdownMenuItem(value: option, child: Text(option)),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _diagnosisOption = value;
                          _diagnosisController.text = value == 'Other' ? '' : value ?? '';
                        }),
              ),
              if (_diagnosisOption == 'Other') ...[
                const SizedBox(height: 12),
                AppTextField(
                  controller: _diagnosisController,
                  label: 'Custom diagnosis',
                  hint: 'Enter diagnosis',
                  enabled: !_saving,
                ),
              ],
              const SizedBox(height: 16),
              AppTextField(
                controller: _schoolController,
                label: 'School',
                hint: 'Enter school (optional)',
                prefixIcon: Icons.school_outlined,
                enabled: !_saving,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _gradeOption,
                decoration: const InputDecoration(
                  labelText: 'Grade (optional)',
                  prefixIcon: Icon(Icons.grade_outlined),
                ),
                items: [
                  for (final option in _gradeOptions)
                    DropdownMenuItem(value: option, child: Text(option)),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          _gradeOption = value;
                          _gradeController.text = value == 'Other' ? '' : value ?? '';
                        }),
              ),
              if (_gradeOption == 'Other') ...[
                const SizedBox(height: 12),
                AppTextField(
                  controller: _gradeController,
                  label: 'Custom grade',
                  hint: 'Enter grade',
                  enabled: !_saving,
                ),
              ],
              const SizedBox(height: 16),
              AppTextField(
                controller: _homeroomController,
                label: 'Homeroom',
                hint: 'Enter the child\'s homeroom',
                prefixIcon: Icons.meeting_room_outlined,
                enabled: !_saving,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _therapistController,
                label: 'Therapist',
                hint: 'Enter the child\'s therapist',
                prefixIcon: Icons.psychology_outlined,
                enabled: !_saving,
              ),
              const SizedBox(height: 16),
              const Text(
                'Care notes',
                style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _careNotesController,
                enabled: !_saving,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Sensitive to transitions and crowded spaces...',
                ),
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(
                label: widget.editMode ? 'Save profile' : 'Continue to triggers',
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
