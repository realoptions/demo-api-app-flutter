import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:realoptions/blocs/density/density_bloc.dart';
import 'package:realoptions/blocs/density/density_state.dart';
import 'package:realoptions/blocs/options/options_bloc.dart';
import 'package:realoptions/blocs/options/options_state.dart';
import 'package:flutter/material.dart';
import 'package:realoptions/blocs/select_model/select_model_bloc.dart';
import 'package:realoptions/components/CustomPadding.dart';
import 'package:realoptions/components/CustomTextFields.dart';
import 'package:realoptions/models/api_request.dart';
import 'package:realoptions/models/forms.dart';
import 'package:realoptions/blocs/form/form_bloc.dart';
import 'package:realoptions/models/models.dart';

Widget getField(BuildContext context, String valueAtLastSubmit,
    InputConstraint constraint) {
  final ThemeData themeData = Theme.of(context);
  return PaddingForm(
      child: Row(children: [
    Expanded(
        child: NumberTextField(
      labelText: constraint.name,
      defaultValue: valueAtLastSubmit,
      type: constraint.fieldType,
      lowValue: constraint.lower ?? double.negativeInfinity,
      highValue: constraint.upper ?? double.infinity,
      onSaved: (String key, num value) =>
          context.read<FormBloc>().onSave(constraint.inputType, key, value),
    )),
    IconButton(
      color: themeData.primaryColor,
      icon: Icon(Icons.help),
      onPressed: () {
        showDialog(
            context: context,
            builder: (BuildContext context) {
              return AlertDialog(
                  content: Text(constraint.description ??
                      'No description available for ${constraint.name}.'));
            });
      },
    )
  ]));
}

class InputForm extends StatefulWidget {
  const InputForm({super.key});

  @override
  State<InputForm> createState() => _InputFormState();
}

class _InputFormState extends State<InputForm> {
  /// One key per mounted form, not one per class.
  ///
  /// This was `static final`, so every InputForm shared a single GlobalKey:
  /// mount the widget twice and the second `Form` registers the same key,
  /// which Flutter rejects outright as a duplicate GlobalKey - and short of
  /// throwing, `validate()`/`save()` would drive whichever form grabbed the
  /// key last rather than the one the button sits in. On the State it is
  /// created with the instance it identifies.
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext _) {
    return BlocBuilder<FormBloc, Iterable<FormItem>>(builder: (context, data) {
      List<Widget> formFields = data.map<Widget>((FormItem formItem) {
        return getField(
            context, formItem.valueAtLastSubmit, formItem.constraint);
      }).toList();
      formFields.add(PaddingForm(child: FormButton(formKey: _formKey)));
      return SingleChildScrollView(
          key: PageStorageKey("Form"),
          child: Form(
              // `always` revalidates all ten fields on every keystroke of any
              // of them. The defaults the form opens with are all valid, so the
              // only thing it bought was the work; errors still show as soon as
              // the field in question has been touched.
              autovalidateMode: AutovalidateMode.onUserInteraction,
              key: _formKey,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: formFields)));
    });
  }
}

class FormButton extends StatelessWidget {
  const FormButton({super.key, required this.formKey});
  final GlobalKey<FormState> formKey;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ButtonStyle style = ElevatedButton.styleFrom(
      foregroundColor: Colors.black,
      backgroundColor: theme.colorScheme.secondary,
    );
    return BlocBuilder<DensityBloc, DensityState>(
        builder: (context, densityData) {
      return BlocBuilder<OptionsBloc, OptionsState>(
          builder: (context, optionsData) {
        // Either half in flight means the submit is not finished. `&&` let the
        // button back while one of the two calls was still out - and the two
        // are fired as a pair, so the gap is ordinary, not theoretical.
        if (densityData.isFetching || optionsData.isFetching) {
          return const CircularProgressIndicator();
        }
        return BlocBuilder<SelectModelBloc, Model>(builder: (context, model) {
          return ElevatedButton(
            style: style,
            onPressed: () {
              // Validate returns true if the form is valid, or false
              // otherwise.
              if (formKey.currentState!.validate()) {
                formKey.currentState!.save();
                // The save wrote every field into the bloc; publish it, so what
                // the form renders is what was actually submitted.
                context.read<FormBloc>().onFormSaved();
                final CalculationRequest request = SubmitBody(
                  model: model,
                  formBody: context.read<FormBloc>().getCurrentForm(),
                ).toRequest();
                context.read<DensityBloc>().getDensity(request);
                context.read<OptionsBloc>().getOptions(request);
              }
            },
            child: Text('Submit'),
          );
        });
      });
    });
  }
}
