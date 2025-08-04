import 'package:flutter/material.dart';
// import 'package:barcode_widget/barcode_widget.dart'; // Uncomment if using BarcodeWidget
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'HomeTabNavigator.dart';

// Assuming these classes are defined elsewhere in your project
// import 'FullScreenImagePage.dart';
// import 'FullScreenBarcodePage.dart';

class ProductDetailsPage extends StatefulWidget { // Renamed for clarity
  // final String upc; // Remove the UPC if product info is passed directly
  final Map<String, dynamic>? productDetails; // Accept the product info map

  const ProductDetailsPage({super.key, this.productDetails}); // Accept as parameter

  @override
  State<ProductDetailsPage> createState() => _ProductDetailsPageState();
}

class _ProductDetailsPageState extends State<ProductDetailsPage> {
  // The static data is no longer needed as we use widget.productDetails
  // final Map<String, String> staticProductInfo = const {
  //   "Serial Number": "SN0000000000",
  //   ...
  // };

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;

    // Check if product details were passed
    final bool hasProductDetails = widget.productDetails != null && widget.productDetails!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Product Details', style: TextStyle(color: Colors.black)),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.01),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: h * 0.02),
            Center(
              child: GestureDetector(
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const FullScreenImagePage(
                      imageUrl: 'images/No-Product-Image-Available.webp', // Or use an image URL from productDetails if available
                      isAsset: true,
                    ),
                  ));
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset( // Or Image.network if you have a URL
                    'images/No-Product-Image-Available.webp', // Placeholder or dynamic image
                    height: h * 0.2,
                    width: w * 0.5,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            SizedBox(height: h * 0.025),
            // If you want to display a barcode based on a value from productDetails
            // SizedBox(height: h * 0.03),
            // Center(
            //   child: GestureDetector(
            //     onTap: () {
            //       // Example: Get UPC/Serial from productDetails
            //       String? barcodeData = widget.productDetails?['Serial Number'] ?? widget.productDetails?['Batch Code'];
            //       if (barcodeData != null) {
            //         Navigator.push(context, MaterialPageRoute(
            //           builder: (_) => FullScreenBarcodePage(data: barcodeData),
            //         ));
            //       }
            //     },
            //     child: BarcodeWidget(
            //       barcode: Barcode.code128(),
            //       data: widget.productDetails?['Serial Number'] ?? widget.productDetails?['Batch Code'] ?? 'N/A', // Example data source
            //       width: w * 0.6,
            //       height: 70,
            //       drawText: true,
            //     ),
            //   ),
            // ),
            SizedBox(height: h * 0.03),
            Padding(
              padding: EdgeInsets.only(left: w * 0.05),
              child: hasProductDetails
                  ? Column(
                children: widget.productDetails!.entries.map((entry) {
                  // Ensure key and value are strings for display
                  String key = entry.key.toString();
                  String value = entry.value.toString();
                  return InfoRow(label: key, value: value);
                }).toList(),
              )
                  : const Center(
                child: Text(
                  'No product details available.',
                  style: TextStyle(fontSize: 16, color: Colors.grey),
                ),
              ),
            ),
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
      //           //  Implement navigation to History if needed
      //             Navigator.pushAndRemoveUntil(
      //               context,
      //               MaterialPageRoute(builder: (_) => HomeTabNavigator()),
      //                   (route) => false,
      //             );
      //             Future.delayed(Duration.zero, () {
      //               HomeTabNavigator.globalKey.currentState?.goToHistoryTab();
      //             });
      //           },
      //           child: Column(
      //             mainAxisSize: MainAxisSize.min,
      //             children: [
      //               Icon(FontAwesomeIcons.clock, color: Colors.grey),
      //               Text("History", style: TextStyle(fontSize: 10, color: Colors.grey)),
      //             ],
      //           ),
      //         ),
      //         SizedBox(
      //           width: 48,
      //           height: 48,
      //           child: Container(
      //             decoration: BoxDecoration(
      //               color: const Color(0xFF0092B4),
      //               borderRadius: BorderRadius.circular(12),
      //             ),
      //             child: IconButton(
      //               icon: Icon(Icons.qr_code_scanner, color: Colors.white, size: 28),
      //               onPressed: () => Navigator.of(context).pop(),
      //             ),
      //           ),
      //         ),
      //         GestureDetector(
      //           onTap: () {
      //             // Implement navigation to Profile/Connect if needed
      //             Navigator.pushAndRemoveUntil(
      //               context,
      //               MaterialPageRoute(builder: (_) => HomeTabNavigator()),
      //                   (route) => false,
      //             );
      //             Future.delayed(Duration.zero, () {
      //               HomeTabNavigator.globalKey.currentState?.goToProfileTab();
      //             });
      //           },
      //           child: Column(
      //             mainAxisSize: MainAxisSize.min,
      //             children: [
      //               Icon(FontAwesomeIcons.link, color: Colors.grey),
      //               Text("Connect", style: TextStyle(fontSize: 10, color: Colors.grey)),
      //             ],
      //           ),
      //         ),
      //       ],
      //     ),
      //   ),
      // ),
    );
  }
}

// Keep the InfoRow, FullScreenImagePage, and FullScreenBarcodePage classes as they are
// (Assuming they are defined elsewhere or included in the same file)

class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const InfoRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 130,
                child: Text('$label:',
                    style: const TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: Text(value)),
          ],
        ),
      ),
    );
  }
}

class FullScreenImagePage extends StatelessWidget {
  final String imageUrl;
  final bool isAsset;
  const FullScreenImagePage(
      {super.key, required this.imageUrl, this.isAsset = false});

  @override
  Widget build(BuildContext context) {
    final imageWidget = isAsset
        ? Image.asset(imageUrl)
        : Image.network(imageUrl, errorBuilder: (context, error, stackTrace) {
      // Handle image loading errors
      return const Icon(Icons.error, size: 50, color: Colors.red);
    });

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          minScale: 0.5,
          maxScale: 3.0,
          child: imageWidget,
        ),
      ),
    );
  }
}

// class FullScreenBarcodePage extends StatelessWidget {
//   final String data;
//   const FullScreenBarcodePage({super.key, required this.data});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.white,
//       appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
//       body: Center(
//         child: InteractiveViewer(
//           panEnabled: true,
//           minScale: 0.5,
//           maxScale: 3.0,
//           child: BarcodeWidget(
//             barcode: Barcode.code128(),
//             data: data,
//             width: MediaQuery.of(context).size.width * 0.9,
//             height: MediaQuery.of(context).size.width * 0.4,
//             drawText: true,
//             color: Colors.white,
//             backgroundColor: Colors.black,
//           ),
//         ),
//       ),
//     );
//   }
// }
