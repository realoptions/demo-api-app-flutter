import 'package:realoptions/components/CustomTextFields.dart';
import 'package:realoptions/models/forms.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:realoptions/blocs/form/form_bloc.dart';

void main() {
  test('correct initial state', () async {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Float,
          name: "somename",
          inputType: InputType.Market,
          description: "hello")
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    expect(bloc.state,
        [FormItem(constraint: constraints[0], valueAtLastSubmit: "2.00")]);
  });
  test('formValues is changed after onSave', () {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Integer,
          name: "num_u",
          inputType: InputType.Market,
          description: "hello")
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    final initFormValues = bloc.getCurrentForm();
    expect(initFormValues, {});
    bloc.onSave(InputType.Market, "num_u", 7);
    final formValues = bloc.getCurrentForm();
    expect(formValues,
        {"num_u": SubmitItems(inputType: InputType.Market, value: 7)});
  });
  test('onFormSaved publishes what onSave recorded', () {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Float,
          name: "asset",
          inputType: InputType.Market,
          description: "hello")
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    // Before any submit the field shows the API default.
    expect(bloc.state.single.valueAtLastSubmit, "2.00");
    // A save writes the values; without publishing them the state kept naming
    // the default, and anything rebuilt from the state came back to it.
    bloc.onSave(InputType.Market, "asset", 2.5);
    bloc.onFormSaved();
    expect(bloc.state.single.valueAtLastSubmit, "2.50");
  });

  test('onFormSaved leaves an untouched field on its default', () {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Integer,
          name: "num_u",
          inputType: InputType.Market,
          description: "hello"),
      InputConstraint(
          defaultValue: 0.05,
          upper: 1,
          lower: 0,
          fieldType: FieldType.Float,
          name: "quantile",
          inputType: InputType.Market,
          description: "hello"),
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    bloc.onSave(InputType.Market, "num_u", 7);
    bloc.onFormSaved();
    expect(bloc.state.map((item) => item.valueAtLastSubmit), ["7", "0.05"]);
  });

  test('an unchanged save does not emit again', () async {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Float,
          name: "asset",
          inputType: InputType.Market,
          description: "hello")
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    bloc.onSave(InputType.Market, "asset", 2.5);
    bloc.onFormSaved();
    final emitted = <Iterable<FormItem>>[];
    final subscription = bloc.stream.listen(emitted.add);
    // Same values, so the new state compares equal and the bloc drops it - a
    // re-tap of Submit must not rebuild every field for nothing.
    bloc.onFormSaved();
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();
    expect(emitted, isEmpty);
  });

  test('formValues is changed after onSave is called twice', () {
    List<InputConstraint> constraints = [
      InputConstraint(
          defaultValue: 2,
          upper: 3,
          lower: 1,
          fieldType: FieldType.Integer,
          name: "num_u",
          inputType: InputType.Market,
          description: "hello")
    ];
    FormBloc bloc = FormBloc(constraints: constraints);
    bloc.onSave(InputType.Market, "num_u", 6);
    final initFormValues = bloc.getCurrentForm();
    expect(initFormValues,
        {"num_u": SubmitItems(inputType: InputType.Market, value: 6)});
    bloc.onSave(InputType.Market, "num_u", 7);
    final formValues = bloc.getCurrentForm();
    expect(formValues,
        {"num_u": SubmitItems(inputType: InputType.Market, value: 7)});
  });
}
