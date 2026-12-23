import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

class NoDailyTask extends StatelessWidget {
  final String? title;
  final String? message;
  final IconData? icon;
  final Color? accentColor;
  final bool isVideo;

  const NoDailyTask({
    super.key,
    this.title,
    this.message,
    this.icon,
    this.accentColor,
    this.isVideo = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveIcon = icon ?? (isVideo ? Icons.videocam_off_rounded : Icons.assignment_late_outlined);
    final effectiveTitle = title ?? (isVideo ? 'No Videos Available' : 'no-tasks-available'.tr());
    final effectiveMessage = message ??
        (isVideo
            ? 'New short videos are being added regularly.\nPlease check back in a little while to earn coins!'
            : 'no-tasks-available-message'.tr());

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 30.h),
          decoration: BoxDecoration(
            color: const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(24.r),
            border: Border.all(
              color: const Color(0xFFEDE6DA),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Circular Butter-Yellow Icon Badge
              Container(
                width: 72.w,
                height: 72.w,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF6D6),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFF2E5B5),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ).createShader(bounds),
                  blendMode: BlendMode.srcIn,
                  child: Icon(
                    effectiveIcon,
                    size: 34.sp,
                    color: Colors.white,
                  ),
                ),
              ),

              SizedBox(height: 18.h),

              // Title
              Text(
                effectiveTitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17.5.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF262426),
                  letterSpacing: -0.2,
                ),
              ),

              SizedBox(height: 8.h),

              // Subtitle / Description
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 270.w),
                child: Text(
                  effectiveMessage,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5.sp,
                    color: const Color(0xFF6B6A75),
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
