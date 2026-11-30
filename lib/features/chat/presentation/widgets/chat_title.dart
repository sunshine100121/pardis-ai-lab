import 'package:flutter/material.dart';

import '../../../../core/design/app_design.dart';

/// PALA is the concise owner-facing chat brand; the subtitle identifies
/// the current model, server or conversation kind.
class ChatTitle extends StatelessWidget {
  final String subtitle;
  const ChatTitle({super.key, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Keep the full PALA title visible at 21 pt beside the three actions.
        FittedBox(
          key: const Key('app-title'),
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            TextSpan(
              // The app is branded PALA. Keeping the former upstream product
              // name beside it clipped the 21pt header on narrow phones.
              text: 'PALA',
              style: TextStyle(color: c.accent),
            ),
            style: context.text.headline.copyWith(fontSize: 21),
            maxLines: 1,
          ),
        ),
        Text(
          subtitle,
          style: context.text.caption.copyWith(color: c.textFaint),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
