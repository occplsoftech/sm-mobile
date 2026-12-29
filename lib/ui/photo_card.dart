import 'dart:io';

import 'package:flutter/material.dart';

import 'services.dart';

/// A picture that is needed: take it, look at it, take it again.
class PhotoCard extends StatelessWidget {
  const PhotoCard(this.slot, this.label, this.path, this.checked, this.take, {super.key});
  final String slot, label;
  final String? path;
  final bool checked;
  final VoidCallback take;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, missing = checked && path == null;
    return Card(
        shape: missing
            ? RoundedRectangleBorder(side: BorderSide(color: Theme.of(context).colorScheme.error, width: 2), borderRadius: BorderRadius.circular(16))
            : null,
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              if (path != null)
                ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(path!), height: 170, fit: BoxFit.cover, cacheWidth: 800, semanticLabel: label,
                        errorBuilder: (_, _, _) => const SizedBox(height: 60, child: Icon(Icons.image_outlined)))),
              if (missing) Text(t('photoMissing'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 15)),
              OutlinedButton.icon(key: Key('take-$slot'), onPressed: take, icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t(path == null ? 'takePhoto' : 'takeAgain'))),
            ])));
  }
}
