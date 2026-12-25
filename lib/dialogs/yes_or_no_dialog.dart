import 'package:flutter/material.dart';

class YesOrNoDialog extends StatelessWidget {
  const YesOrNoDialog(
      {super.key,
      required this.title,
      required this.successBtnText,
      required this.dangerBtnText});

  final String title;
  final String successBtnText;
  final String dangerBtnText;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDestructive = dangerBtnText.toLowerCase().contains('delete');
    final successIsCancel = successBtnText.toLowerCase() == 'cancel';
    return AlertDialog(
      title: Text(title),
      actions: [
        if (successIsCancel)
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(successBtnText),
          )
        else
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(successBtnText),
          ),
        if (isDestructive)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: () => Navigator.pop(context, false),
            child: Text(dangerBtnText),
          )
        else
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => Navigator.pop(context, false),
            child: Text(dangerBtnText),
          ),
      ],
    );
  }
}
