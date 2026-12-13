import 'dart:async';

import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/problem_text.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// A form's request: busy while it runs; then the failure's message, either
/// under the field it's about or for the whole form; and a countdown after a
/// 429 (`Retry-After`, PLAN §10.4). Every address gets the same messages:
/// nothing here depends on the address (PLAN §10.2).
mixin SubmitState<T extends StatefulWidget> on State<T> {
  bool busy = false;

  /// The form's message after a failure, or null.
  String? failure;

  /// Messages under fields, by the API's field name.
  Map<String, String> fieldFailures = const {};

  /// The last failure, for screens that offer a way on (sign in, ask for a
  /// new link); null after a success.
  ApiProblem? problem;

  /// Seconds left before the form can be sent again, after a 429.
  int? waitSeconds;

  Timer? _countdown;

  static const _defaultWait = Duration(seconds: 30);

  /// Runs [action]. True when it succeeded. A failure's field codes for
  /// [fields] go under those fields; any other failure becomes [failure].
  Future<bool> submit(
    Future<void> Function() action, {
    Set<String> fields = const {},
  }) async {
    setState(() {
      busy = true;
      problem = null;
      failure = null;
      fieldFailures = const {};
    });
    try {
      await action();
      return true;
    } on ApiProblem catch (problem) {
      if (mounted) {
        showProblem(problem, fields: fields);
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  /// Shows [problem] as [submit] does.
  void showProblem(ApiProblem problem, {Set<String> fields = const {}}) {
    final l10n = context.l10n;
    final byField = <String, String>{
      if (problem.code == 'validation_failed')
        for (final field in fields)
          if (problem.fieldCode(field) case final code?)
            field: ?codeText(l10n, code),
    };
    setState(() {
      this.problem = problem;
      fieldFailures = byField;
      failure = byField.isEmpty ? problemText(l10n, problem) : null;
    });
    if (problem.code == 'rate_limited' || problem.status == 429) {
      _startCountdown(problem.retryAfter ?? _defaultWait);
    }
  }

  void _startCountdown(Duration wait) {
    _countdown?.cancel();
    final seconds = wait.inSeconds < 1 ? 1 : wait.inSeconds;
    setState(() => waitSeconds = seconds);
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final left = (waitSeconds ?? 0) - 1;
      setState(() => waitSeconds = left > 0 ? left : null);
      if (left <= 0) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }
}
