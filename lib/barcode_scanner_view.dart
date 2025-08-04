import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:collection/collection.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:intl/intl.dart';
import 'package:light/light.dart';
import 'package:path_provider/path_provider.dart';
import 'package:secuqr1/product_details_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'ProductDetailsPage.dart';
import 'colors/appcolor.dart';
import 'detector_view.dart';
import 'profile.dart';
import 'painters/barcode_detector_painter.dart';
import 'history.dart';
import 'result_qr.dart';
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'main.dart'; // Adjust path based on your folder structure
import 'package:geolocator/geolocator.dart';


class BarcodeScannerView extends StatefulWidget {
  const BarcodeScannerView({super.key});

  @override
  State<BarcodeScannerView> createState() => _BarcodeScannerViewState();
}

enum QRCodeState { waiting, scanning, successful }

class _BarcodeScannerViewState extends State<BarcodeScannerView> with WidgetsBindingObserver {
  final BarcodeScanner _barcodeScanner = BarcodeScanner(); // Scans ALL supported formats by default
  bool _canProcess = true;
  bool _isBusy = false;
  CustomPaint? _customPaint;
  String? _text;
  CameraLensDirection _cameraLensDirection = CameraLensDirection.back;
  double _barcodeSize = 0;
  Size? _cameraSize;
  Timer? _captureTimer;
  Timer? _resetZoomTimer;
  bool _isCapturing = false;
  bool _isCameraInitialized = false;
  double lastX = 0, lastY = 0, lastZ = 0;
  double shakeThreshold = 15.0;
  bool isShaking = false;
  Uint8List? _croppedImageBytes;
  bool isDialogVisible_captured = false;
  bool isDialogVisible_validate = false;
  bool isDialogVisible_result = false;
  double currentZoomLevel = 1.0;
  DateTime? _lastQRCodeDetectedTime;
  bool _isReinitializing = false;
  StreamSubscription? _accelerometerSubscription;
  bool _isLoading = false;
  bool _cameraPause = false;
  late BuildContext loadingDialogContext;
  bool _isButtonDisabled = false;
  QRCodeState _qrCodeState = QRCodeState.waiting;
  String str3 = " ";
  int? _qrStatus;
  bool _isCameraLockedByOtherApp = false;


  // Flags for focus & zoom
  bool _isFocusLocked = false;
  bool _isZoomDone = true;

  late CameraService _cameraService;
  CameraController? _cameraController;
  bool EnableBarode=true;
  DateTime? _pauseTime;
  bool _isAppMinimized = false;


  Light? _light;
  bool _isAutoFlashOn = false;
  bool _isDark = false;
  StreamSubscription? _lightSensorSubscription;
  Timer? _flashEnableTimer;
  Key _detectorViewKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resetState();
    reset_pause();
    _initializeGlobalCamera(); // Initialize global camera
    _startResetZoomTimer();
    _startLightSensor();
    _startAccelerometerListener();
  }


  void reset_pause() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('lastPauseTime'); // This will make pauseTime = null
  }
  void _startLightSensor() {
    _light = Light();
    try {
      _lightSensorSubscription = _light!.lightSensorStream.listen((lux) {
        if (!_isAutoFlashOn && !_cameraPause && !_isCapturing) {
          final bool isNowDark = lux < 12; // Adjust threshold as needed
          if(mounted) {
            setState(() {
              _isDark = isNowDark;
            });
          }
          if (_isDark && !_isAutoFlashOn) {
            _flashEnableTimer = Timer(const Duration(seconds: 3), () {
              if (_isDark && mounted && !_isAutoFlashOn) {
                _turnOnFlash();
              }
              _flashEnableTimer = null;
            });
          } else if (!_isDark && _isAutoFlashOn) {
            _turnOffFlash();
          }
        }
      });
    } catch (e) {
      debugPrint("Light sensor error: $e");
    }
  }

  Future<void> _turnOnFlash() async {
    if (_isAutoFlashOn || _cameraController == null||isDialogVisible_captured) return;
    try {
      _cameraController!.setFlashMode(FlashMode.torch);
      if(mounted) {
        setState(() {
          _isAutoFlashOn = true;
        });
      }
    } catch (e) {
      debugPrint("Failed to turn on flash: $e");
    }
  }

  Future<void> _turnOffFlash() async {
    if (!_isAutoFlashOn || _cameraController == null) return;
    try {
      _cameraController!.setFlashMode(FlashMode.off);
      if(mounted) {
        setState(() {
          _isAutoFlashOn = false;
        });
      }
    } catch (e) {
      debugPrint("Failed to turn off flash: $e");
    }
  }

  void _resetState() {
    _canProcess = true;
    _isBusy = false;
    _customPaint = null;
    _text = null;
    _barcodeSize = 0;
    _isCapturing = false;
    _isCameraInitialized = true;
    currentZoomLevel = 1.0;
    _isZoomDone = true;
    _isFocusLocked = false;
    _qrCodeState = QRCodeState.waiting;
    _isLoading = false;
    _cameraPause = false;
    isDialogVisible_captured = false;
    isDialogVisible_result=false;
    isDialogVisible_validate=false;
    _isAutoFlashOn = false;
    _isDark = false;
    _lastQRCodeDetectedTime = null;
    // --- ADD THESE TIMER CANCELLATIONS ---
    _captureTimer?.cancel();
    _captureTimer = null; // Clear reference
    _stabilityCheckTimer?.cancel();
    _stabilityCheckTimer = null; // Clear reference

    // -------------------------------------
  }
  Future<void> _initializeGlobalCamera() async {
    _cameraService = CameraService(); // Get singleton instance
    _cameraController = _cameraService.cameraController;

    enableStabilization();
    if (_cameraController != null &&
        _cameraController!.value.isInitialized) {
      if(mounted) {
        setState(() {
          _isCameraInitialized = true;
        });
      }
    } else {
      await _cameraService.initializeCamera();
      // _cameraController!.setFlashMode(FlashMode.off);

      _isCameraInitialized = true;
      if (!mounted) return;
      if(mounted) {
        setState(() {
          _cameraController = _cameraService.cameraController;
        });
      }
    }
  }

  bool _isDeviceStable(Rect barcodeRect, Size screenSize) {
    final bool isCentered = barcodeRect.center.dy > screenSize.height * 0.3 &&
        barcodeRect.center.dy < screenSize.height * 0.7 &&
        barcodeRect.center.dx > screenSize.width * 0.3 &&
        barcodeRect.center.dx < screenSize.width * 0.7;
    final bool isSizeGood = _barcodeSize > 10000 && _barcodeSize < 40000;
    return isCentered && isSizeGood && !isShaking;
  }

  Timer? _stabilityCheckTimer;
  void _startStabilityCheck(Rect barcodeRect, Size screenSize) {
    _stabilityCheckTimer?.cancel();
    _stabilityCheckTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (_isDeviceStable(barcodeRect, screenSize)) {
        _stabilityCheckTimer?.cancel();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isCapturing) {
            _captureImage(barcodeRect); // Capture immediately
          }
        });
      }
    });
  }

  void _startAccelerometerListener() {
    final List<double> deltaHistory = [];
    const int windowSize = 15;
    _accelerometerSubscription = accelerometerEvents.listen((event) {
      if (!mounted) return;
      final double magnitude =
          event.x.abs() + event.y.abs() + event.z.abs();
      deltaHistory.add(magnitude);
      if (deltaHistory.length > windowSize) {
        deltaHistory.removeAt(0);
      }
      final avgMagnitude =
          deltaHistory.reduce((a, b) => a + b) / deltaHistory.length;
      final bool isShakingNow = avgMagnitude > shakeThreshold;
      if (isShakingNow != isShaking && mounted) {
        setState(() {
          isShaking = isShakingNow;
        });
        if (!isShaking) {
          _adjustZoomIfStable();
        }
      }
    });
  }

  Future<void> _adjustZoomIfStable() async {
    if (!isShaking &&
        _cameraController != null &&
        _cameraController!.value.isInitialized &&
        !_isZoomDone &&
        !_isCapturing) {
      final targetZoom = 1.3;
      if (currentZoomLevel < targetZoom) {
        if(mounted) {
          setState(() => _isZoomDone = false);
        }
        await _smoothZoomTo(targetZoom, MediaQuery.of(context).size);
        if(mounted) {
          setState(() {
            _isZoomDone = true;
          });
        }
      }
    }
  }

  Future<void> _adjustZoom(double barcodeSize, Rect barcodeBoundingBox,
      Size screenSize) async {
    if (barcodeSize >= 6000 || isShaking) return;
    double targetZoomLevel = 5.0 - ((barcodeSize / 125) * 0.0625);
    targetZoomLevel = targetZoomLevel.clamp(1.5, 4.0);

    bool nearEdge = barcodeBoundingBox.left < 50 ||
        barcodeBoundingBox.right > (screenSize.width - 50) ||
        barcodeBoundingBox.top < 50 ||
        barcodeBoundingBox.bottom > (screenSize.height - 50);
    if (nearEdge) {
      targetZoomLevel = targetZoomLevel.clamp(1.5, 3.0);
    }

    if (currentZoomLevel >= targetZoomLevel) return;
    if(mounted) {
      setState(() {
        _isZoomDone = false;
      });
    }

    await _smoothZoomTo(targetZoomLevel, screenSize);
    if(mounted) {
      setState(() {
        _isZoomDone = true;
      });
    }
  }

  Future<void> _smoothZoomTo(double targetZoomLevel, Size screenSize,
      {Duration duration = const Duration(milliseconds: 300)}) async {
    int steps = (duration.inMilliseconds / 16).round(); // ~60fps
    double zoomIncrement =
        (targetZoomLevel - currentZoomLevel) / steps;
    for (int i = 0; i < steps; i++) {
      if (isShaking) break;
      currentZoomLevel += zoomIncrement;
      currentZoomLevel = currentZoomLevel.clamp(1.0, 4.0);
      try {
        await _cameraController!.setZoomLevel(currentZoomLevel);
      } catch (e) {
        debugPrint("Zoom error: $e");
      }
      await Future.delayed(const Duration(milliseconds: 16));
    }
    await _cameraController!.setZoomLevel(currentZoomLevel);
  }

  void showTopSnackbar(BuildContext context, String message) {
    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
        ),
      ),
    );
    overlay.insert(overlayEntry);
    Future.delayed(const Duration(seconds: 1), () {
      overlayEntry.remove();
    });
  }

  @override
  void dispose() {
    _captureTimer?.cancel();
    _resetZoomTimer?.cancel();
    _canProcess = false;
    _barcodeScanner.close();
    _accelerometerSubscription?.cancel();
    if (_isAutoFlashOn) {
      _turnOffFlash();
    }

    if (_flashEnableTimer?.isActive ?? false) {
      _flashEnableTimer!.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            _isCameraInitialized
                ? DetectorView(
              key: _detectorViewKey,
              title: 'Barcode Scanner',
              customPaint: _customPaint,
              text: _text,
              onImage: (inputImage) {
                if (!isDialogVisible_captured &&
                    !_isCapturing &&
                    !_isBusy) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!_isCapturing && !_isBusy) {
                      _processImage(inputImage, screenSize);
                    }
                  });
                }
              },
              initialCameraLensDirection: _cameraLensDirection,
              onCameraLensDirectionChanged: (value) =>

                  setState(() => _cameraLensDirection = value),
              qrCodeState: _qrCodeState,
            )
                : const Center(child: CircularProgressIndicator()),
            if (_isLoading)
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
      // bottomNavigationBar: BottomAppBar(
      //   color: Colors.white,
      //   child: Container(
      //     height: 70,
      //     child: Row(
      //       mainAxisAlignment: MainAxisAlignment.spaceAround,
      //       children: [
      //         GestureDetector(
      //           onTap: () {
      //             Navigator.pushReplacement(
      //               context,
      //               MaterialPageRoute(builder: (context) => Scan_history_Page()),
      //             );
      //           },
      //           child: Column(
      //             mainAxisSize: MainAxisSize.min,
      //             children: [
      //               Icon(FontAwesomeIcons.clock),
      //               Text("History", style: TextStyle(fontSize: 10)),
      //             ],
      //           ),
      //         ),
      //
      //         IconButton(
      //           icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
      //           onPressed: () {}, // Already in camera page
      //         ),
      //
      //         GestureDetector(
      //           onTap: () {
      //             Navigator.pushReplacement(
      //               context,
      //               MaterialPageRoute(builder: (context) => ProfileApp()),
      //             );
      //           },
      //           child: Column(
      //             mainAxisSize: MainAxisSize.min,
      //             children: [
      //               Icon(FontAwesomeIcons.link),
      //               Text("Connect", style: TextStyle(fontSize: 10)),
      //             ],
      //           ),
      //         ),
      //
      //       ],
      //     ),
      //   ),
      // ),
    );
  }

  // Add this at class level
  bool _isProcessingBarcode = false;

  bool _isInGracePeriod = false; // Prevents immediate re-scan after return

  Future<void> _processImage(InputImage inputImage, Size screenSize) async {
    // 🔒 Strong guard — block if busy, paused, or already processing
    if (!_canProcess ||
        _isBusy ||
        _isCapturing ||
        _cameraPause ||
        _isProcessingBarcode ||
        _isInGracePeriod) {
      return;
    }

    _isBusy = true;

    if (mounted) {
      setState(() {
        _text = '';
      });
    }

    try {
      final barcodes = await _barcodeScanner.processImage(inputImage);
      if (barcodes.isEmpty) {
        _isBusy = false;
        _checkQRCodeTimeout();
        return;
      }

      // === QR Code Handling ===
      final qrCode = barcodes.firstWhereOrNull((b) => b.format == BarcodeFormat.qrCode);
      if (qrCode != null) {
        final barcodeRect = qrCode.boundingBox;

        // 🔴 CRITICAL: Wait for valid previewSize before proceeding
        final previewSize = _cameraController?.value.previewSize;
        if (previewSize == null) {
          debugPrint("Skipped QR processing: previewSize not ready");
          return; // Prevent crash in _setFixedFocus
        }

        final size = barcodeRect.width * barcodeRect.height *
            (previewSize.width / screenSize.width) *
            (previewSize.height / screenSize.height);

        _cancelResetZoomTimer();
        _lastQRCodeDetectedTime = DateTime.now();

        if (inputImage.metadata?.size != null && inputImage.metadata?.rotation != null) {
          final painter = BarcodeDetectorPainter(
            barcodes,
            inputImage.metadata!.size!,
            inputImage.metadata!.rotation!,
            _cameraLensDirection,
                (calculatedSize) {
              SchedulerBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;

                setState(() {
                  _barcodeSize = calculatedSize;
                });

                final barcodeRect = qrCode.boundingBox;

                if (_barcodeSize < 6000) {
                  _adjustZoom(calculatedSize, barcodeRect, screenSize);
                } else if (_barcodeSize >= 6000 && !_isCapturing) {
                  if (mounted) {
                    setState(() {
                      _qrCodeState = QRCodeState.scanning;
                    });
                  }
                  // ✅ Only call if previewSize is confirmed non-null
                  _startStabilityCheck(barcodeRect, screenSize);
                  _startCaptureTimer(barcodeRect);
                }
              });
            },
            _cameraSize ?? Size.zero,
          );

          if (mounted) {
            setState(() {
              _customPaint = CustomPaint(painter: painter);
              _qrCodeState = QRCodeState.scanning;
            });
          }
        }

        return; // Exit early after QR handling
      }

      // === Non-QR Barcode Handling ===
      final barcode = barcodes.firstWhereOrNull((b) =>
      b.format != BarcodeFormat.qrCode &&
          b.rawValue != null &&
          b.rawValue!.isNotEmpty);

      if (barcode == null) {
        _isBusy = false;
        return;
      }

      if (EnableBarode) {
        final String rawValue = barcode.rawValue!;

        if (mounted) {
          setState(() {
            _isProcessingBarcode = true;
            _isCapturing = true;
            _cameraPause = true;
          });
        }

        // Pause preview to stop further frames
        try {
          await _cameraController?.pausePreview();
        } catch (e) {
          debugPrint("Failed to pause preview: $e");
        }

        // Delay navigation to allow UI to settle
        Future.delayed(const Duration(milliseconds: 100), () {
          if (!mounted || !_isProcessingBarcode) return;

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ProductDetailsPage1(upc: rawValue),
            ),
          ).then((_) {
            if (!mounted) return;

            // Enter grace period
            setState(() {
              _isInGracePeriod = true;
              _isProcessingBarcode = false;
              _isCapturing = false;
              _cameraPause = false;
              _qrCodeState = QRCodeState.waiting;
            });

            // Resume preview safely
            _cameraController?.resumePreview().catchError((e) {
              debugPrint("Failed to resume preview: $e");
            });

            // Exit grace period after delay
            Future.delayed(const Duration(seconds: 1, milliseconds: 500), () {
              if (mounted) {
                setState(() {
                  _isInGracePeriod = false;
                });
              }
            });
          });
        });
      }
    } catch (e, stack) {
      debugPrint('Error processing image: $e\n$stack');
    } finally {
      if (mounted) {
        _isBusy = false;
      }
      _checkQRCodeTimeout();
    }
  }
  void _handleBarcodeScanned(String upc) {
    // Stop further scanning temporarily
    _cameraController?.pausePreview();

    // Navigate to Product Details Page
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsPage1(upc: upc),
      ),
    ).then((_) {
      // When returning, resume scanning
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _startScanning(); // Re-initialize camera preview
        }
      });
    });

    // Optional: Give user feedback
    // showTopSnackbar(context, "Barcode scanned: $upc");
  }
  void _checkQRCodeTimeout() {
    if (_lastQRCodeDetectedTime != null &&
        DateTime.now().difference(_lastQRCodeDetectedTime!).inMinutes >= 3) {
      _resetZoomLevel1();
    }
  }

  void _resetZoomLevel1() {
    if (currentZoomLevel != 1.0) {
      currentZoomLevel = 1.0;
      _cameraController?.setZoomLevel(currentZoomLevel);
    }
  }

  void _cancelResetZoomTimer() {
    _resetZoomTimer?.cancel();
  }

  void _startResetZoomTimer() {
    _resetZoomTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_isCapturing) {
        _resetZoomLevel();
      }
    });
  }

  void _resetZoomLevel() async {
    if(mounted) {
      setState(() {
        currentZoomLevel = 1.0;
      });
    }
    if (_cameraController != null) {
      await _cameraController!.setZoomLevel(currentZoomLevel);
    }
  }

  void _startScanning() {
    _cameraController!.setFlashMode(FlashMode.off);
    _resetZoomLevel();
    if (_isLoading || _isReinitializing) return;
    if(mounted) {
      setState(() {
        _isLoading = true;
        _isCapturing = false;
        isDialogVisible_captured = false;
        isDialogVisible_result=false;
        isDialogVisible_validate=false;
        _isZoomDone = true;
        _isReinitializing = false;
        _isButtonDisabled = false;
      });
    }
    _captureTimer?.cancel();
    _resetZoomTimer?.cancel();
    _resetState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _resetFocus();
        _startResetZoomTimer();
        _cameraController?.resumePreview();
        if(mounted) {
          setState(() {
            _isLoading = false;
            _isReinitializing = false;
            _cameraPause = false;
            _qrCodeState = QRCodeState.waiting;
          });
        }
      }
    });
  }

  Future<void> _captureImage(Rect? barcodeRect) async {
    // === ADD THIS CHECK AT THE VERY BEGINNING (as discussed previously) ===
    if (_isCapturing) {
      debugPrint("Capture attempt blocked: Already capturing.");
      return; // Exit immediately if a capture is already ongoing
    }
    // ======================================================================

    if (_cameraPause ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized ||
        !_isZoomDone ||
        isShaking ||
        !mounted) {
      debugPrint("Capture attempt blocked: Pre-check failed.");
      return;
    }

    try {
      if(mounted) {
        setState(() {
          _isCapturing = true; // Set the flag immediately upon starting
          _customPaint = null;
        });
      }

      // --- Rest of your existing checks and setup ---
      if (isShaking) {
        showTopSnackbar(context, "Waiting for camera to stabilize...");
        // Consider how this interacts with _isCapturing flag
        return;
      }

      // --- Focus ---
      await _setFixedFocus(barcodeRect);

      // --- Take Picture ---
      final XFile image = await _cameraController!.takePicture(); // This is the line that fails if called twice

      // --- Process Image ---
      final Uint8List imageBytes = await image.readAsBytes();
      final InputImage inputImage = InputImage.fromFilePath(image.path);
      final barcodes = await _barcodeScanner.processImage(inputImage);

      if (barcodes.isEmpty) {
        // Reset capture state if no barcodes found
        if(mounted) {
          setState(() {
            _isCapturing = false;
            _barcodeSize = 0;
          });
        }
        return;
      }

      final Barcode qrCode = barcodes.first;
      final Rect boundingBox = qrCode.boundingBox;

      // --- Pause Preview ---
      _cameraController?.setFlashMode(FlashMode.off);
      await _cameraController?.pausePreview(); // Pause after taking the picture
      _cameraController?.setFlashMode(FlashMode.off);

      // --- Image Processing (Cropping, Resizing) ---
      final img.Image? originalImage = img.decodeImage(imageBytes);
      if (originalImage == null) {
        debugPrint("Failed to decode captured image.");
        // Decide how to handle this, maybe just reset flags?
        // _startScanning(); // This might be too aggressive, consider resetting flags only
        if(mounted) {
          setState(() {
            _isCapturing = false; // Allow new captures
          });
        }
        // Resume preview if needed immediately
        if (_cameraController != null && !_cameraController!.value.isStreamingImages) {
          try {
            await _cameraController?.resumePreview();
          } catch (e) {
            debugPrint("Error resuming preview after decode failure: $e");
          }
        }
        return; // Exit the function
      }

      // --- Cropping Logic (Corrected based on your file) ---
      final int cropX = boundingBox.left.toInt();
      final int cropY = boundingBox.top.toInt();
      final int cropWidth = boundingBox.width.toInt();
      final int cropHeight = boundingBox.height.toInt();

      // Adjust crop coordinates to be within image bounds
      final int adjustedX = cropX.clamp(0, originalImage.width - cropWidth);
      final int adjustedY = cropY.clamp(0, originalImage.height - cropHeight);

      // Crop the image with padding
      final img.Image croppedImage = img.copyCrop(
        originalImage,
        x: adjustedX - 35, // Add padding
        y: adjustedY - 35,
        width: cropWidth + 70,  // Add padding (35 * 2)
        height: cropHeight + 70, // Add padding (35 * 2)
      );

      // --- Resize the cropped image (Define 'resizedImage' here) ---
      // This is the line that was causing the "Undefined name" error.
      // It should be defined before trying to use it in encodePng().
      final img.Image resizedImage = // <-- Define 'resizedImage'
      img.copyResize(croppedImage, width: 512, height: 512); // Resize to 512x512

      // --- Encode to PNG ---
      // Now 'resizedImage' is defined and can be used.
      final Uint8List pngData = Uint8List.fromList(img.encodePng(resizedImage));
      _croppedImageBytes = pngData; // Store the processed image bytes

      // --- Show Dialog ---
      if (_croppedImageBytes != null && !isDialogVisible_captured && mounted) {
        setState(() {
          isDialogVisible_captured = true;
        });
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: buildCaptureDialog,
        );
      }

    } catch (e, stackTrace) {
      debugPrint('Error capturing image: $e\n$stackTrace');
      // Ensure flags are reset on error
    } finally {
      // --- ALWAYS Reset Capture Flags ---
      // Even if an error occurs, we need to allow new captures eventually.
      // However, be careful about timing with resumePreview.
      if(mounted) {
        setState(() {
          _isCapturing = false; // Allow new captures
          // _cameraPause = false; // Usually pause is set when showing dialog, don't reset here unless needed
        });
      }
      if(_isAutoFlashOn && _isCapturing)
        await  _cameraController?.setFlashMode(FlashMode.off);
      // --- Resume Preview ---
      // Resume after state flags are reset in finally block
      if (_cameraController != null && !_cameraController!.value.isStreamingImages) {
        try {
          await _cameraController?.resumePreview();
          debugPrint("Preview resumed after capture attempt.");
        } catch (e) {
          debugPrint("Error resuming preview after capture: $e");
        }
      }
    }
  }

  Future<void> _setFixedFocus(Rect? barcodeRect) async {
    if (_cameraPause ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized) return;

    try {
      Offset focusPoint = const Offset(0.5, 0.5); // Default center
      if (barcodeRect != null) {
        final previewSize = _cameraController!.value.previewSize;
        if (previewSize == null) {
          debugPrint("Cannot set focus: previewSize is null");
          return; // 🔴 Prevent crash
        }
        final centerX = (barcodeRect.left + barcodeRect.right) / 2;
        final centerY = (barcodeRect.top + barcodeRect.bottom) / 2;
        final normalizedX = centerX / previewSize.width;
        final normalizedY = centerY / previewSize.height;
        focusPoint = Offset(
          normalizedX.clamp(0.0, 1.0),
          normalizedY.clamp(0.0, 1.0),
        );
      }

      // ✅ Only call if preview size is available
      await _cameraController!.setFocusPoint(focusPoint);
      await Future.delayed(const Duration(milliseconds: 150));
    } catch (e) {
      debugPrint('Error setting fixed focus: $e'); // Safe catch
    }
  }

  void _startCaptureTimer(Rect? barcodeRect) {
    _captureTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_isCapturing || !_isZoomDone || isShaking || _cameraPause) return;
      // if (_barcodeSize > 43000) {
      //   if (mounted) {
      //     showTopSnackbar(context,
      //         "Adjust your distance from the QR code for better clarity.");
      //   }
      //   _cameraController?.setZoomLevel(currentZoomLevel - 0.5);
      //   return;
      // }
      _setFixedFocus(barcodeRect);
      _captureImage(barcodeRect);
    });
  }

  Future<String?> getAndroidId() async {
    final deviceInfo = DeviceInfoPlugin();
    final androidInfo = await deviceInfo.androidInfo;
    return androidInfo.id;
  }
  void showValidationLoadingDialog(BuildContext context) {

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return WillPopScope(
          onWillPop: () async => false, // Prevent back press while loading
          child: AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            contentPadding: const EdgeInsets.all(24),
            content: SizedBox(
              height: 150,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Animated circular progress indicator with scale animation
                  ScaleTransition(
                    scale: Tween<double>(begin: 0.5, end: 1.0).animate(
                      CurvedAnimation(
                        parent: ModalRoute.of(context)!.animation!,
                        curve: Curves.easeOutBack,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0092B4).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const CircularProgressIndicator(
                        color: Color(0xFF0092B4),
                        strokeWidth: 4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    "Validating...",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0092B4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Please wait while we validate the QR code",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
  Future<void> sendImageToApi(Uint8List imageBytes) async {
    isDialogVisible_validate=true;
    showValidationLoadingDialog(context);
    var uuid = Uuid();
    String sessId = uuid.v1();
    String scndVal = str3;
    String latLong = await _getCurrentLocation();
    String mobiOs = await _getDeviceOS();
    String uniqId = uuid.v1();
    String uniqIdWithoutHyphens = uniqId.replaceAll('-', '');
    String scndDtm = DateFormat("yyyy-MM-dd HH-mm").format(DateTime.now());
    String origIp = await _getIpAddress();
    // Ensure no trailing space in the URL
    final url = Uri.parse('https://scnapi.secuqr.com/api/vldqr');
    final request = http.MultipartRequest('POST', url);
    request.headers.addAll({
      "X-API-Key": "SECUQR",
    });
    request.fields.addAll({
      "sess_id": uniqIdWithoutHyphens,
      "scnd_val": scndVal,
      "lat_long": latLong,
      "mobi_os": mobiOs,
      "uniq_id": uniqIdWithoutHyphens,
      "email_id": "info@SecuQR.com",
      "scnd_dtm": scndDtm,
      "orig_ip": origIp,
      "usr_fone": "+91-9844-63440",
      "consumer_id": "624308",
    });
    request.files.add(
      http.MultipartFile.fromBytes(
        'scnd_img',
        imageBytes,
        filename: 'scanned_image.png',
        contentType: MediaType('image', 'png'),
      ),
    );

    try {
      final response = await request.send();
      final responseData = await http.Response.fromStream(response);
      // Dismiss loading dialog
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (responseData.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(responseData.body);

        final int status = data['status'] ?? -1;
        final Uint8List? binObjBytes = data['binobj'] != null
            ? base64Decode(data['binobj'])
            : null;

        String statusLabel = data['decision'] ?? 'UNKNOWN'; // Use 'decision' for label, provide default
        String message = data["message"] ?? 'No message received';
        int is_prd_info = data["is_prd_info"] ?? 0; // Default to 0 if missing

        // Extract product details if is_prd_info is 1
        Map<String, dynamic>? productDetails;
        if (is_prd_info == 1 && data['prod_info'] != null) {
          final productDetailsRaw = data['prod_info'];
          if (productDetailsRaw is Map) {
            // Cast to the expected type
            productDetails = productDetailsRaw.cast<String, dynamic>();
          } else {
            print("Warning: 'prod_info' is not a valid map in the API response.");
            // Handle potential error or leave productDetails as null
          }
        }
        if(mounted) {
          setState(() {
            _qrStatus = status;
          });
        }

        // Determine which image bytes to save/show (binobj preferred)
        Uint8List imageToShow = binObjBytes ?? imageBytes;

        if (status == 1 || status == 0) { // Assuming status 1 (authenticated) and 0 (duplicate) show dialogs
          await saveScanToSharedPreferences(
              statusLabel, message, scndDtm, imageToShow);

          // Show the result dialog, passing productDetails (could be null)
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (BuildContext context) {
              return _buildResultContentDialog(
                  statusLabel, // label
                  message,     // message
                  context,
                  imageToShow, // qrImageBytes
                  is_prd_info, // is_prd_info
                  productDetails // productDetails (Map or null)
              );
            },
          );
        } else {
          // Handle other status codes if needed, or show a general error
          _showRetryDialog("Something went wrong (Status: $status). Please try again.");
        }
      } else {
        // Handle non-200 HTTP status codes
        print('API Error: Received status code ${responseData.statusCode}');
        _showRetryDialog("Server error (${responseData.statusCode}). Please try again later.");
      }
    } catch (e, s) { // Catching StackTrace as well for better debugging
      print('API Exception: $e\nStack Trace: $s');
      // Ensure loading dialog is dismissed in case of error
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      _showRetryDialog(
          "Unable to reach server. Please check your internet connection.");
      // Optionally re-throw or handle specific exceptions
      // e.g., SocketException for network issues
    }
  }
  Future<String> _getCurrentLocation() async {
    LocationPermission permission = await Geolocator.checkPermission();

    // If permission is denied, request it
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    // If still denied after request, return default value
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return "0.0,0.0";
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      return "${position.latitude},${position.longitude}";
    } catch (e) {
      debugPrint("Failed to get location: $e");
      return "0.0,0.0";
    }
  }

  Future<String> _getDeviceOS() async {
    DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      return "Android ${androidInfo.version.release}";
    } else if (Platform.isIOS) {
      IosDeviceInfo iosInfo = await deviceInfo.iosInfo;
      return "iOS ${iosInfo.systemVersion}";
    }
    return "Unknown";
  }

  Future<String> _getIpAddress() async {
    try {
      final response = await http.get(Uri.parse('https://api64.ipify.org?format=json'));
      if (response.statusCode == 200) {
        return json.decode(response.body)['ip'] ?? "";
      }
    } catch (e) {
      print("IP fetch error: $e");
    }
    return "";
  }
  Future<void> _resetFocus() async {
    if (_cameraController != null &&
        _cameraController!.value.isInitialized) {
      try {
        await Future.delayed(const Duration(milliseconds: 200));
        await _cameraController!
            .setFocusPoint(const Offset(0.5, 0.5)); // Center of screen
      } catch (e) {
        debugPrint("Failed to reset focus: $e");
      }
    }
  }

  Future<void> _showRetryDialog(String errorMessage) async {
    final screenWidth = MediaQuery.of(context).size.width;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return WillPopScope(
          onWillPop: () async {
            Navigator.of(context).pop(); // Close the dialog
            _startScanning(); // Go back to scanning
            return false; // Prevent default pop
          },
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            backgroundColor: Colors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Error Icon
                  Icon(Icons.error_outline, size: screenWidth * 0.15, color: Colors.redAccent),
                  const SizedBox(height: 16),

                  // Title
                  const Text(
                    "Something went wrong!",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF333333),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Error Message
                  Text(
                    errorMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF555555),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Retry Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context); // Close dialog
                        if (_croppedImageBytes != null) {
                          sendImageToApi(_croppedImageBytes!);
                        } else {
                          _startScanning();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        "Retry",
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Cancel Button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pop(); // Close the dialog
                        _startScanning(); // Go back to scanning

                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.grey[800],
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Colors.grey),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        "Cancel",
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }


  Widget buildCaptureDialog(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return WillPopScope(
      onWillPop: () async {
        Navigator.of(context).pop();
        _startScanning();
        return false;
      },
      child: Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 8,
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Title Text
              const Text(
                'Tap Check button to ensure its Originality',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 16),

              // Image
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _croppedImageBytes!,
                  width: screenWidth * 0.6, // Responsive image width
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 20),

              // Responsive Buttons Row
              LayoutBuilder(builder: (context, constraints) {
                double buttonFontSize = screenWidth / 25; // Dynamic font size

                return IntrinsicWidth(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Validate Button
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            sendImageToApi(_croppedImageBytes!);
                          },
                          icon: const Icon(Icons.check_circle, color: Colors.green),
                          label: Text(
                            "Check",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: buttonFontSize),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF0F0F0),
                            foregroundColor: Colors.black,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 8),

                      // Scan Again Button
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isButtonDisabled
                              ? null
                              : () {
                            if(mounted) {
                              setState(() {
                                _isButtonDisabled = true;
                              });
                            }
                            Navigator.of(context).pop();
                            _startScanning();
                          },
                          icon: const Icon(Icons.camera_alt, color: Color(0xFF0092B4)),
                          label: Text(
                            "Re-Scan",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: buttonFontSize),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF0F0F0),
                            foregroundColor: Colors.black,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }


  // Assuming this function is inside your _BarcodeScannerViewState class

// Add this helper method inside your _BarcodeScannerViewState class if not adding it locally below
  void _navigateToProductDetails(
      BuildContext context, Map<String, dynamic> productDetails) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsPage(productDetails: productDetails),
      ),
    ).then((_) {
      // Resume scanning when returning from ProductDetailsPage
      if (mounted) {

        // --- CRITICAL: Cancel any pending timers ---
        _captureTimer?.cancel();
        _stabilityCheckTimer?.cancel();
        // ------------------------------------------

        // --- Reset flags that might prevent capture ---
        // Be careful about _cameraPause if the camera is actually paused.
        // _startScanning handles pausing/resuming.
        if(mounted) {
          setState(() {
            _isCapturing = false; // Ensure this is false
            _isBusy = false; // Ensure this is false
            _isProcessingBarcode =
            false; // Ensure this is false if used in non-QR path
            _qrCodeState = QRCodeState.waiting; // Reset UI state
            _customPaint = null; // Clear overlay
            _text = '';
            // Keep _croppedImageBytes if needed, or clear if appropriate
            // _croppedImageBytes = null; // Depends on desired behavior
          });
        }

        // --- Resume scanning logic ---
        // Use _startScanning to properly re-initialize state, or carefully resume manually
        _startScanning(); // This calls _resetState and should handle things correctly now

        // --- Alternative (Manual Resume - if _startScanning is too heavy) ---
        /*
      // Ensure camera controller exists and is initialized
      if (_cameraController != null && _cameraController!.value.isInitialized) {
        // Resume the camera preview if it was paused
        _cameraController!.resumePreview().catchError((e) {
          debugPrint("Failed to resume preview after ProductDetailsPage: $e");
        });
        // Re-enable image processing callbacks from DetectorView
        _canProcess = true;
        debugPrint("Scanner state manually resumed after returning from ProductDetailsPage.");
      } else {
        debugPrint("Camera controller not ready in manual resume, re-initializing...");
        _initializeGlobalCamera().catchError((e) {
           debugPrint("Error re-initializing camera: $e");
        });
      }
      */
        // --- End Alternative ---
      }
    });
  }
// Updated _buildResultContentDialog function
  Widget _buildResultContentDialog(
      String label,
      String message,
      BuildContext context,
      Uint8List? qrImageBytes,
      int is_prd_info,
      Map<String, dynamic>? productDetails,
      ) {
    Color resultColor;
    IconData resultIcon;
    IconData resultIcon1 = FontAwesomeIcons.shield;
    String resultTitle;
    double cen = 20;
    String resultMessage1;
    isDialogVisible_validate=false;
    isDialogVisible_result=true;



    // Determine UI elements based on _qrStatus
    switch (_qrStatus) {
      case 1:
        resultColor = Colors.green;
        resultIcon = Icons.check_circle;
        resultTitle = "Genuine";
        resultMessage1 = "Your Product is Secured & Authenticated by SecuQR";
        cen = 5;
        break;
      case 0:
        resultColor = Colors.red;
        resultIcon = Icons.cancel;
        resultTitle = "Duplicate";
        resultMessage1 = "Not an authenticated\nSecuQR product";
        cen = 30;
        break;
      default:
        resultColor = Colors.orange;
        resultIcon = Icons.error;
        resultTitle = "Error";
        resultMessage1 = "This product is not\nRecognized by SecuQR";
        break;
    }

    return WillPopScope(
      onWillPop: () async {
        // Handle back button press
        Navigator.of(context).pop(); // Dismiss dialog
        _startScanning(); // Restart scanning
        return false; // Prevent default navigation behavior
      },
      child: Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: cen),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(resultIcon1, size: 40, color: resultColor),
                      Icon(resultIcon, color: Colors.white, size: 20),
                    ],
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Roboto',
                        color: resultColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (qrImageBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    qrImageBytes,
                    height: 200,
                    width: 200,
                    fit: BoxFit.cover,
                  ),
                ),
              const SizedBox(height: 24),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: resultColor,
                ),
              ),
              const SizedBox(height: 24),

              // Conditionally show Product Details button
              if (is_prd_info == 1 && productDetails != null) ...[
                SizedBox(
                  width: 200, // Set width
                  child: ElevatedButton(
                    onPressed: () {
                      // Close the current dialog first
                      Navigator.of(context).pop();

                      isDialogVisible_result=false;

                      // Navigate to ProductDetailsPage1 and pass productDetails
                      _navigateToProductDetails(context, productDetails);
                    },
                    child: const Text(
                      "Product Details",
                      style: TextStyle(fontSize: 15),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0092B4),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 12), // Match padding
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap, // Optional: for tighter touch area if needed
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Close Button - Matching size and style
              SizedBox(
                width: 200, // Match the width of Product Details button
                child: ElevatedButton(
                  onPressed: _isButtonDisabled
                      ? null
                      : () {
                    if(mounted) {
                      setState(() {
                        _isButtonDisabled = true;
                      });
                    }
                    Navigator.of(context).pop();

                    isDialogVisible_result=false;
                    _startScanning();
                  },
                  child: const Text("Close", style: TextStyle(fontSize: 15)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade200,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 12), // Match padding
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap, // Optional
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> saveScanToSharedPreferences(
      String status,String message, String dateTime, Uint8List image) async {
    final prefs = await SharedPreferences.getInstance();
    final historyList = prefs.getStringList('scanHistory') ?? [];
    ScanHistoryItem item =
    ScanHistoryItem(status: status, dateTime: dateTime, image: image);
    historyList.add(jsonEncode(item.toJson()));
    await prefs.setStringList('scanHistory', historyList);
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    final prefs = await SharedPreferences.getInstance();

    // Always turn off torch when app lifecycle changes
    if (_cameraController?.value.flashMode == FlashMode.torch) {
      _cameraController?.setFlashMode(FlashMode.off);
    }

    if (state == AppLifecycleState.paused) {
      // Handle flash turn off
      if (_cameraController?.value.flashMode == FlashMode.torch) {
        _cameraController?.setFlashMode(FlashMode.off);
        if (mounted) {
          setState(() {
            _isAutoFlashOn = false;
          });
        }
      }

      try {
        await _cameraController?.pausePreview();
      } catch (e) {
        debugPrint("Failed to pause preview: $e");
      }

      _isAppMinimized = true;
      _pauseTime = DateTime.now();
      prefs.setString('lastPauseTime', _pauseTime!.toIso8601String());
    } else if (state == AppLifecycleState.resumed) {
      if (mounted) {
        setState(() {
          _isAutoFlashOn = false;
        });
      }

      _isAppMinimized = false;

      final pauseString = prefs.getString('lastPauseTime');
      DateTime? pauseTime = pauseString != null
          ? DateTime.tryParse(pauseString)
          : null;
      final duration = DateTime.now().difference(pauseTime ?? DateTime.now());

      debugPrint("App resumed after ${duration.inSeconds} seconds");

      bool shouldReinit = false;

      // ✅ Try testing the camera's ability to stream
      if (_cameraController != null) {
        try {
          await _cameraController!.startImageStream((image) {});
          await _cameraController!.stopImageStream();
          _isCameraLockedByOtherApp = false;
          debugPrint("Camera stream test passed. No reinit needed.");
        } catch (e) {
          _isCameraLockedByOtherApp = true;
          debugPrint("Camera stream test failed: $e");

          // ✅ Only reinit if the pause duration is long enough (user probably opened camera app)
          if (duration.inSeconds >= 3) {
            debugPrint(
                "Camera might have been used by another app. Will reinit.");
            shouldReinit = true;
          }
        }
      }

      // ✅ Fallback: also reinit if no stream available at all
      if (_cameraController == null ||
          !_cameraController!.value.isInitialized) {
        shouldReinit = true;
      }

      if (shouldReinit) {
        // Your full reinitialization code...
        debugPrint("\nReinitializing camera...\n");

        setState(() {
          _isLoading = true;
          _cameraController = null;
          _isCameraInitialized = false;
        });

        try {
          print("Stopping image stream...");
          await _cameraController?.stopImageStream();
        } catch (e) {
          debugPrint("Error stopping image stream: $e");
        }

        try {
          print("Disposing old camera service...");
          _captureTimer?.cancel();
          _resetZoomTimer?.cancel();
          await _cameraService.disposeCamera();
        } catch (e) {
          debugPrint("Error disposing camera: $e");
        }

        try {
          print("Initializing new camera...");
          await _cameraService.initializeCamera();
          _cameraController = _cameraService.cameraController;

          if (mounted) {
            setState(() {
              _isCameraInitialized = true;
              _isLoading = false;
              _qrCodeState = QRCodeState.waiting;
              _customPaint = null;
              _text = null;
              _detectorViewKey = UniqueKey();
            });
          }

          if (isDialogVisible_validate || isDialogVisible_captured || isDialogVisible_result) {
            try {
              _cameraService.cameraController.pausePreview();
              //  await _cameraController?.pausePreview();
              setState(() {
                _cameraPause = true;
              });
            } catch (e) {
              debugPrint("Failed to pause camera preview after reinit: $e");
            }
          }
          else {
            _startResetZoomTimer();
            _resetState();
          }

          _isCameraLockedByOtherApp = false; // ✅ Reset after success
        } catch (e) {
          debugPrint("Error initializing camera: $e");
        }
      } else {
        if (!isDialogVisible_captured) {
          try {
            await _cameraController?.resumePreview();
          } catch (e) {
            debugPrint("Failed to resume preview: $e");
          }
        }
      }

      reset_pause();
    }
  }




}

class ScanHistoryItem {
  final String status;
  final String dateTime;
  final Uint8List image;

  ScanHistoryItem(
      {required this.status,
        required this.dateTime,
        required this.image});

  Map<String, dynamic> toJson() => {
    'status': status,
    'dateTime': dateTime,
    'image': base64Encode(image),
  };

  factory ScanHistoryItem.fromJson(Map<String, dynamic> json) {
    return ScanHistoryItem(
      status: json['status'],
      dateTime: json['dateTime'],
      image: base64Decode(json['image']),
    );
  }
}
