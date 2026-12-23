import 'package:flutter/foundation.dart';

import 'result.dart';

/// Base async command encapsulating execution state and reentrancy guarding.
abstract class Command<T, E> extends ChangeNotifier {
  bool _running = false;
  bool _disposed = false;
  Result<T, E>? _result;

  bool get running => _running;
  Result<T, E>? get result => _result;
  bool get completed => _result?.isOk ?? false;
  bool get error => _result?.isErr ?? false;

  void clearResult() {
    if (_disposed || _result == null) return;
    _result = null;
    _safeNotify();
  }

  /// Executes [action] while preventing re-entrant runs and post-dispose updates.
  ///
  /// [action] should catch expected failures and return [Err]; unexpected
  /// exceptions propagate after [running] is reset to `false`.
  @protected
  Future<void> runAction(Future<Result<T, E>> Function() action) async {
    if (_running || _disposed) return;
    _running = true;
    _result = null;
    _safeNotify();
    if (_disposed) {
      _running = false;
      return;
    }
    try {
      final outcome = await action();
      if (!_disposed) {
        _result = outcome;
      }
    } finally {
      _running = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Zero-argument async command returning [Result].
class Command0<T, E> extends Command<T, E> {
  Command0(this._action);

  final Future<Result<T, E>> Function() _action;

  Future<void> execute() => runAction(_action);
}

/// Single-argument async command returning [Result].
class Command1<T, E, A> extends Command<T, E> {
  Command1(this._action);

  final Future<Result<T, E>> Function(A argument) _action;

  Future<void> execute(A argument) => runAction(() => _action(argument));
}
