import 'dart:io';

import 'package:flutter/material.dart';

import 'look.dart';
import 'services.dart';

/// One question on a page: how far the person is, the question, the answers, and the way on at the bottom.
class StepPage extends StatelessWidget {
  const StepPage({super.key, required this.title, required this.step, required this.steps, required this.question, required this.children,
    required this.bottom, required this.onBack});
  final String title, question;
  final int step, steps;
  final List<Widget> children, bottom;

  /// To the question before this one. At the first one the page is left.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (left, _) {
        if (!left) onBack();
      },
      child: Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                            child: ExcludeSemantics(
                                child: Row(spacing: 6, children: [
                              for (var i = 0; i < steps; i++)
                                Expanded(
                                    child: Container(
                                        height: 7,
                                        decoration: BoxDecoration(
                                            color: i <= step ? Look.pink : const Color(0xfff3dfe8), borderRadius: BorderRadius.circular(4)))),
                            ]))),
                        Expanded(
                            child: SingleChildScrollView(
                                key: ValueKey(step),
                                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
                                  Semantics(header: true, child: Text(question, style: const TextStyle(fontSize: 28, height: 1.3, fontWeight: FontWeight.w700))),
                                  ...children,
                                ]))),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: bottom)),
                      ]))))));
}

class NextButton extends StatelessWidget {
  const NextButton(this.onPressed, {super.key = const Key('next')});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.chevron_right, size: 28), label: Text(Services.of(context).t('nextStep')));
}

/// The picture of a photo question, or the place where it will be.
class PhotoView extends StatelessWidget {
  const PhotoView(this.path, this.label, {super.key});
  final String? path;
  final String label;

  @override
  Widget build(BuildContext context) => AspectRatio(
      aspectRatio: 1,
      child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(24)),
          child: path == null
              ? const ExcludeSemantics(child: Icon(Icons.photo_camera_outlined, size: 96, color: Look.pink))
              : Image.file(File(path!), fit: BoxFit.cover, cacheWidth: 1000, semanticLabel: label,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, size: 60, color: Look.quiet))));
}

/// Take the picture; when it is there, go on or take it again.
List<Widget> photoButtons(BuildContext c, String slot, String? path, VoidCallback take, VoidCallback next) {
  final t = Services.of(c).t;
  return path == null
      ? [FilledButton.icon(key: Key('take-$slot'), onPressed: take, icon: const Icon(Icons.photo_camera_outlined), label: Text(t('takePhoto')))]
      : [
          OutlinedButton.icon(key: Key('take-$slot'), onPressed: take, icon: const Icon(Icons.photo_camera_outlined), label: Text(t('takeAgain'))),
          NextButton(next),
        ];
}

/// What was answered, to look at before it is saved. A tap goes back to that question.
class Answer extends StatelessWidget {
  const Answer(this.name, this.value, this.onTap, {super.key, this.photo});
  final String name, value;
  final String? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(spacing: 12, children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 15, color: Look.quiet)),
                  if (value.isNotEmpty) Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ])),
                if (photo != null)
                  ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(File(photo!), width: 64, height: 64, fit: BoxFit.cover, cacheWidth: 200, excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, size: 40))),
                const Icon(Icons.edit_outlined, color: Look.pinkInk, size: 22),
              ]))));
}
