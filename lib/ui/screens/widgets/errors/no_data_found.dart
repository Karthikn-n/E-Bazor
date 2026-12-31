import 'package:Ebozor/ui/theme/theme.dart';
import 'package:Ebozor/utils/extensions/extensions.dart';
import 'package:Ebozor/utils/ui_utils.dart';
import 'package:flutter/material.dart';

import 'package:Ebozor/utils/app_icon.dart';

class NoDataFound extends StatelessWidget {
  final double? height;
  final String? mainMessage;
  final String? subMessage;
  final String? actionLabel;
  final VoidCallback? onTap;

  const NoDataFound({
    super.key,
    this.onTap,
    this.height,
    this.mainMessage,
    this.subMessage,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: height ?? 300,
              child: UiUtils.getSvg(
                AppIcons.no_data_found,
              ),
            ),
            const SizedBox(
              height: 20,
            ),
            Text(mainMessage == null
                    ? "nodatafound".translate(context)
                    : mainMessage!)
                .size(context.font.extraLarge)
                .color(context.color.territoryColor)
                .bold(weight: FontWeight.w600),
            const SizedBox(
              height: 14,
            ),
            Text(subMessage == null
                    ? "sorryLookingFor".translate(context)
                    : subMessage!)
                .size(context.font.larger)
                .centerAlign(),
            if (onTap != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(actionLabel ?? "Retry"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.color.territoryColor,
                  side: BorderSide(color: context.color.territoryColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
