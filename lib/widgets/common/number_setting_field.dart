import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants.dart';

/// Numeric setting: type a value and press Enter to commit it.
///
/// Parsing and validation live in the provider via [onSubmit].
class NumberSettingField extends StatefulWidget {
  const NumberSettingField({
    super.key,
    required this.label,
    required this.value,
    required this.errorText,
    required this.onSubmit,
    this.enabled = true,
    this.maxDigits,
    this.suffixText,
  });

  final String label;
  final int value;
  final String errorText;
  final bool Function(String text) onSubmit;
  final bool enabled;
  final int? maxDigits;
  final String? suffixText;

  @override
  State<NumberSettingField> createState() => _NumberSettingFieldState();
}

class _NumberSettingFieldState extends State<NumberSettingField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant NumberSettingField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _controller.text = '${widget.value}';
      if (_error != null) _error = null;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && widget.enabled) {
      final text = _controller.text.trim();
      if (text != '${widget.value}') {
        _submit(text, unfocus: false);
      }
    }
  }

  void _submit(String text, {bool unfocus = true}) {
    final accepted = widget.onSubmit(text);
    setState(() => _error = accepted ? null : widget.errorText);
    if (accepted && unfocus) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppConstants.transcodeSettingFieldWidth,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        enabled: widget.enabled,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          if (widget.maxDigits != null)
            LengthLimitingTextInputFormatter(widget.maxDigits),
        ],
        onSubmitted: widget.enabled ? _submit : null,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: widget.label,
          suffixText: widget.suffixText,
          errorText: _error,
          filled: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMediumSmall,
            vertical: 5.0,
          ),
        ),
      ),
    );
  }
}
