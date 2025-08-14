import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:blissbeauty/provider/cart_model.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  bool isLoading = false;
  String? checkoutUrl;
  double subtotal = 0.0;
  double totalTax = 0.0;
  double total = 0.0;
  String currencyCode='';

  Future<void> _createOrFetchCheckout() async {
    final client = GraphQLProvider.of(context).value;
    setState(() {
      isLoading = true;
    });

    final cartModel = context.read<CartModel>();


    final mutation = gql(r'''
      mutation CartCreate($lines: [CartLineInput!]!) {
        cartCreate(input: { lines: $lines }) {
          cart {
            id
            checkoutUrl
            cost {
              subtotalAmount { amount, currencyCode }
              totalTaxAmount { amount, currencyCode }
              totalAmount { amount, currencyCode }
            }
            lines(first: 10) {
              edges {
                node {
                  id
                  quantity
                  merchandise {
                    ... on ProductVariant {
                      id
                      title
                      priceV2 { amount, currencyCode }
                    }
                  }
                }
              }
            }
          }
        }
      }
    ''');

    // Prepare cart lines
    List<Map<String, dynamic>> lines = [];
    for (var edge in cartModel.cart?['lines']['edges'] ?? []) {
      lines.add({
        'quantity': edge['node']['quantity'],
        'merchandiseId': edge['node']['merchandise']['id'],
      });
    }

    final result = await client.mutate(MutationOptions(
      document: mutation,
      variables: {'lines': lines},
    ));

    if (result.hasException) {
      print(result.exception.toString());
      setState(() {
        isLoading = false;
      });
      return;
    }

    final cartData = result.data?['cartCreate']?['cart'];
    if (cartData != null) {
      setState(() {
        print(cartData);
        checkoutUrl = cartData['checkoutUrl'];
         subtotal = double.tryParse(cartData['cost']['subtotalAmount']?['amount'] ?? '0') ?? 0.0;
         totalTax = double.tryParse(cartData['cost']['totalTaxAmount']?['amount'] ?? '0') ?? 0.0;
         total = double.tryParse(cartData['cost']['totalAmount']?['amount'] ?? '0') ?? 0.0;
         currencyCode = cartData['cost']['totalAmount']?['currencyCode'] ?? '0' ?? "";
        isLoading = false;
      });
    }
  }

  Future<void> _goToShopifyCheckout() async {
    if (checkoutUrl != null && await canLaunch(checkoutUrl!)) {
      await launch(checkoutUrl!);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Checkout URL not available")),
      );
    }
  }

  bool _checkoutInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_checkoutInitialized) {
      _checkoutInitialized = true;
      _createOrFetchCheckout(); // Safe here
    }
  }

  @override
  Widget build(BuildContext context) {
    final cartModel = context.watch<CartModel>();
    final lines = cartModel.cart?['lines']['edges'] ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text("Checkout")),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Order Summary",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (var edge in lines)
              ListTile(
                onTap: (){
                  print(edge['node']['cost']['amountPerQuantity']['currencyCode']);
                },
                leading: edge['node']['merchandise']['image'] != null
                    ? Image.network(
                  edge['node']['merchandise']['image']['transformedSrc'],
                  width: 50,
                  height: 50,
                  fit: BoxFit.cover,
                )
                    : const Icon(Icons.shopping_cart),
                title: Text(edge['node']['merchandise']['product']['title']),
                subtitle: Text("Quantity: ${edge['node']['quantity']}"),
                trailing: Text(
                    "${edge['node']['cost']['amountPerQuantity']['currencyCode']} ${((edge['node']['quantity'] ?? 0) *
                        (double.tryParse(edge['node']['cost']['amountPerQuantity']['amount']?.toString() ?? '0') ?? 0)
                    ).toStringAsFixed(2)}",
                ),
              ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Subtotal:"),
                Text("$currencyCode ${subtotal.toStringAsFixed(2)}"),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Estimated Tax:"),
                Text("$currencyCode ${totalTax.toStringAsFixed(2)}"),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Total:", style: TextStyle(fontWeight: FontWeight.bold)),
                Text("$currencyCode ${total.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _goToShopifyCheckout,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(fontSize: 16),
                ),
                child: const Text("Proceed to Payment"),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "You will be redirected to Shopify to complete your purchase.",
              style: TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
          ],
        ),
      ),
    );
  }
}
