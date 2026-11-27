import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/providers/app_state_provider.dart';
import '../../../core/services/photo_storage.dart';

/// Round profile picture; falls back to the first letter of [name].
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 58,
    this.onTap,
    this.showEditBadge = false,
  });

  final String name;
  final String? photoUrl;
  final double size;
  final VoidCallback? onTap;
  final bool showEditBadge;

  @override
  Widget build(BuildContext context) {
    final initial = Center(
      child: Text(
        name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
        style: TextStyle(color: AppColors.primary, fontSize: size * 0.41, fontWeight: FontWeight.bold),
      ),
    );
    final url = photoUrl;
    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? initial
          : Image.network(
              url,
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, _, _) => initial,
            ),
    );
    final child = !showEditBadge
        ? avatar
        : Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(Icons.camera_alt_rounded, size: 12, color: Colors.white),
                ),
              ),
            ],
          );
    if (onTap == null) return child;
    return Semantics(
      button: true,
      label: AppLocalizations.of(context).text('profile_photo_change'),
      child: GestureDetector(onTap: onTap, child: child),
    );
  }
}

/// Lets the user pick, change or remove their own profile photo. It is
/// stored in the couple's folder, so the partner sees it too.
class ProfilePhotoPicker {
  ProfilePhotoPicker._();

  static Future<void> show(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final hasPhoto = appState.myPhotoUrl != null;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
              title: Text(l10n.text('profile_photo_pick')),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded, color: AppColors.primary),
              title: Text(l10n.text('profile_photo_camera')),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                title: Text(l10n.text('profile_photo_remove')),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (action == null) return;

    final previous = appState.myPhotoUrl;
    if (action == 'remove') {
      await appState.setMyPhoto(null);
      if (previous != null) await PhotoStorage.delete([previous]);
      return;
    }

    final coupleId = appState.coupleId;
    if (coupleId == null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.text('profile_photo_failed'))));
      return;
    }
    final picked = await ImagePicker().pickImage(
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) return;
    final url = await PhotoStorage.uploadToCloud(File(picked.path), coupleId, folder: 'avatars');
    if (url == null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.text('profile_photo_failed'))));
      return;
    }
    await appState.setMyPhoto(url);
    if (previous != null) await PhotoStorage.delete([previous]);
  }
}
