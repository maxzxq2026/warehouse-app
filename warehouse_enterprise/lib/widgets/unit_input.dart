import 'package:flutter/material.dart';
import '../utils/quantity_converter.dart';

class UnitInput extends StatefulWidget {
  final int specPerBox;
  final Function(int totalBottles, String unit) onChanged;
  final String labelText;

  const UnitInput({
    super.key,
    required this.specPerBox,
    required this.onChanged,
    required this.labelText,
  });

  @override
  State<UnitInput> createState() => _UnitInputState();
}

enum _Unit { box, bottle }

class _UnitInputState extends State<UnitInput> {
  final _controller = TextEditingController();
  _Unit _selectedUnit = _Unit.box;
  String? _errorText;
  int _lastValidBottles = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onValueChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onValueChanged);
    _controller.dispose();
    super.dispose();
  }

  String get _unitString =>
      _selectedUnit == _Unit.box ? 'box' : 'bottle';

  void _onValueChanged() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = null);
      final total = 0;
      if (total != _lastValidBottles) {
        _lastValidBottles = total;
        widget.onChanged(total, _unitString);
      }
      return;
    }

    final parsed = int.tryParse(text);
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = '请输入有效数量');
      return;
    }

    setState(() => _errorText = null);
    final totalBottles = _selectedUnit == _Unit.box
        ? QuantityConverter.toBottles(parsed, 0, widget.specPerBox)
        : parsed;

    if (totalBottles != _lastValidBottles) {
      _lastValidBottles = totalBottles;
      widget.onChanged(totalBottles, _unitString);
    }
  }

  void _onUnitChanged(Set<_Unit> units) {
    final unit = units.firstOrNull;
    if (unit == null || unit == _selectedUnit) return;

    final text = _controller.text.trim();
    final parsed = int.tryParse(text);

    setState(() => _selectedUnit = unit);

    if (parsed != null && parsed > 0) {
      if (unit == _Unit.box) {
        final parts = QuantityConverter.toBoxesAndBottles(parsed, widget.specPerBox);
        _controller.text = parts[0].toString();
      } else {
        final bottles = QuantityConverter.toBottles(parsed, 0, widget.specPerBox);
        _controller.text = bottles.toString();
      }
    }

    _onValueChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.labelText, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  errorText: _errorText,
                  errorMaxLines: 1,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SegmentedButton<_Unit>(
              segments: const [
                ButtonSegment(value: _Unit.box, label: Text('箱')),
                ButtonSegment(value: _Unit.bottle, label: Text('瓶')),
              ],
              selected: {_selectedUnit},
              onSelectionChanged: _onUnitChanged,
            ),
          ],
        ),
      ],
    );
  }
}
