import 'package:realoptions/models/forms.dart';
import 'package:realoptions/components/CustomTextFields.dart';
import 'package:bloc/bloc.dart';

class FormItem {
  final String valueAtLastSubmit;
  final InputConstraint constraint;
  FormItem({required this.valueAtLastSubmit, required this.constraint});
  @override
  bool operator ==(other) {
    if (other is! FormItem) {
      return false;
    }

    if (valueAtLastSubmit != other.valueAtLastSubmit) {
      return false;
    }
    if (constraint != other.constraint) {
      return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(valueAtLastSubmit, constraint);
}

final StringUtils stringUtils = StringUtils();

class FormBloc extends Cubit<Iterable<FormItem>> {
  final List<InputConstraint> constraints;
  final Map<String, SubmitItems> _formValues = {};
  FormBloc({required this.constraints}) : super(_onSubmit({}, constraints));

  static String _getValueAtLastSubmit(
    Map<String, SubmitItems> formValues, //can be empty
    InputConstraint constraint, //can't be null
  ) {
    //formValues take precedence
    SubmitItems? formValue = formValues[constraint.name];
    if (formValue != null) {
      // Formatted the way the field would have shown it (2 decimals for a
      // float, none for an integer) rather than with a bare `toString`, so a
      // value that came back from a submit is rendered exactly like the
      // default it replaced.
      return stringUtils.getStringFromValue(
          constraint.fieldType, formValue.value);
    }
    return stringUtils.getStringFromValue(
        constraint.fieldType, constraint.defaultValue);
  }

  static List<FormItem> _onSubmit(
      Map<String, SubmitItems> formValues, List<InputConstraint> constraints) {
    return constraints.map<FormItem>((constraint) {
      return FormItem(
          constraint: constraint,
          valueAtLastSubmit: _getValueAtLastSubmit(formValues, constraint));
    }).toList();
  }

  void onSave(InputType inputType, String key, num value) {
    _formValues[key] = SubmitItems(inputType: inputType, value: value);
  }

  /// Publishes the values a completed `Form.save()` just recorded.
  ///
  /// [onSave] only writes into [_formValues]; the state stream is what the form
  /// renders, so without this call the emitted [FormItem]s stay on the API
  /// defaults forever and `valueAtLastSubmit` names something that never
  /// happened. Any field rebuilt from the state - after a model switch, or
  /// whenever a page is remounted - then came back showing defaults instead of
  /// what was submitted.
  ///
  /// One emit for the whole save, called by the submit button once every field
  /// has written in, rather than one per field.
  void onFormSaved() {
    final List<FormItem> next = _onSubmit(_formValues, constraints);
    // Cubit's own duplicate check compares states with `==`, and a List's `==`
    // is identity, so it can never fire for a freshly built list. Compare the
    // items instead - FormItem compares by value - so re-tapping Submit does
    // not rebuild all ten fields to show the numbers they already show.
    if (_sameAs(state, next)) return;
    emit(next);
  }

  static bool _sameAs(Iterable<FormItem> current, List<FormItem> next) {
    if (current.length != next.length) return false;
    return current.toList().asMap().entries.every(
        (MapEntry<int, FormItem> entry) => entry.value == next[entry.key]);
  }

  Map<String, SubmitItems> getCurrentForm() {
    return _formValues;
  }
}
