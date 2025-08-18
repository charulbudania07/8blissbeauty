import 'package:blissbeauty/custom_textformfield.dart';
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
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _address1Controller = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();

  Future<void> _createOrFetchCheckout() async {
    final client = GraphQLProvider.of(context).value;
    setState(() => isLoading = true);

    final cartModel = context.read<CartModel>();

    // prepare new lines from your local cart model
    List<Map<String, dynamic>> newLines = [];
    for (var edge in cartModel.cart?['lines']['edges'] ?? []) {
      newLines.add({
        'quantity': edge['node']['quantity'],
        'merchandiseId': edge['node']['merchandise']['id'],
      });
    }

    String? cartId = cartModel.cart?['id']; // check if Shopify cart exists

    // if NO cart yet → CREATE one
    if (cartId == null) {
      final result = await client.mutate(MutationOptions(
        document: gql(r'''
        mutation CartCreate($lines: [CartLineInput!]!) {
          cartCreate(input: { lines: $lines }) {
            cart {
              id
              checkoutUrl
              cost {
                subtotalAmount { amount currencyCode }
                totalTaxAmount { amount currencyCode }
                totalAmount { amount currencyCode }
              }
              lines(first: 20) {
                edges {
                  node {
                    id
                    quantity
                    merchandise {
                      ... on ProductVariant {
                        id
                        title
                        priceV2 { amount currencyCode }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      '''),
        variables: {'lines': newLines},
      ));

      if (result.hasException) {
        print(result.exception.toString());
        setState(() => isLoading = false);
        return;
      }

      final cartData = result.data?['cartCreate']?['cart'];
      if (cartData != null) {
        setState(() {
          checkoutUrl = cartData['checkoutUrl'];
          subtotal = double.tryParse(cartData['cost']['subtotalAmount']?['amount'] ?? '0') ?? 0.0;
          totalTax = double.tryParse(cartData['cost']['totalTaxAmount']?['amount'] ?? '0') ?? 0.0;
          total = double.tryParse(cartData['cost']['totalAmount']?['amount'] ?? '0') ?? 0.0;
          currencyCode = cartData['cost']['totalAmount']?['currencyCode'] ?? "";
          isLoading = false;
        });
      }// for new cart
      return;
    }

    // --- CART EXISTS → we need to check if items should be added or updated ---
    final existingEdges = cartModel.cart?['lines']['edges'] ?? [];
    final existingMap = {
      for (var edge in existingEdges)
        edge['node']['merchandise']['id']: {
          'lineId': edge['node']['id'],
          'quantity': edge['node']['quantity'],
        }
    };

    List<Map<String, dynamic>> addLines = [];
    List<Map<String, dynamic>> updateLines = [];

    for (var line in newLines) {
      final merchId = line['merchandiseId'];
      final newQty = line['quantity'];
      if (existingMap.containsKey(merchId)) {
        // item already in cart → UPDATE if qty changed
        if (existingMap[merchId]!['quantity'] != newQty) {
          updateLines.add({
            'id': existingMap[merchId]!['lineId'],
            'quantity': newQty,
          });
        }
      } else {
        // new item → ADD
        addLines.add(line);
      }
    }

    // --- perform GraphQL mutations ---
    if (addLines.isNotEmpty) {
      await client.mutate(MutationOptions(
        document: gql(r'''
        mutation CartLinesAdd($cartId: ID!, $lines: [CartLineInput!]!) {
          cartLinesAdd(cartId: $cartId, lines: $lines) {
            cart {
              id
              checkoutUrl
              cost {
                subtotalAmount { amount currencyCode }
                totalAmount { amount currencyCode }
              }
              lines(first: 20) {
                edges {
                  node {
                    id
                    quantity
                    merchandise { ... on ProductVariant { id title } }
                  }
                }
              }
            }
          }
        }
      '''),
        variables: {'cartId': cartId, 'lines': addLines},
      ));
    }

    if (updateLines.isNotEmpty) {
      await client.mutate(MutationOptions(
        document: gql(r'''
        mutation CartLinesUpdate($cartId: ID!, $lines: [CartLineUpdateInput!]!) {
          cartLinesUpdate(cartId: $cartId, lines: $lines) {
            cart {
              id
              checkoutUrl
              cost {
                subtotalAmount { amount currencyCode }
                totalAmount { amount currencyCode }
              }
              lines(first: 20) {
                edges {
                  node {
                    id
                    quantity
                    merchandise { ... on ProductVariant { id title } }
                  }
                }
              }
            }
          }
        }
      '''),
        variables: {'cartId': cartId, 'lines': updateLines},
      ));
    }

    // fetch final cart
    final finalResult = await client.query(QueryOptions(
      fetchPolicy: FetchPolicy.networkOnly,
      document: gql(r'''
      query GetCart($cartId: ID!) {
        cart(id: $cartId) {
          id
          checkoutUrl
          cost {
            subtotalAmount { amount currencyCode }
            totalTaxAmount { amount currencyCode }
            totalAmount { amount currencyCode }
          }
          lines(first: 20) {
            edges {
              node {
                id
                quantity
                merchandise { ... on ProductVariant { id title } }
              }
            }
          }
        }
      }
    '''),
      variables: {'cartId': cartId},
    ));
    if (finalResult.hasException) {
      print(finalResult.exception.toString());
      setState(() => isLoading = false);
      return;
    }

    final cartData = finalResult.data?['cart'];
    if (cartData != null) {
      setState(() {
        checkoutUrl = cartData['checkoutUrl'];
        subtotal = double.tryParse(cartData['cost']['subtotalAmount']?['amount'] ?? '0') ?? 0.0;
        totalTax = double.tryParse(cartData['cost']['totalTaxAmount']?['amount'] ?? '0') ?? 0.0;
        total = double.tryParse(cartData['cost']['totalAmount']?['amount'] ?? '0') ?? 0.0;
        currencyCode = cartData['cost']['totalAmount']?['currencyCode'] ?? "";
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
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Contact',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "Enter your Email or Phone Number", controller: _emailController),
                    SizedBox(height: 8),
                    Text(
                      'Delivery',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "Full Name", controller: _fullNameController),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "Postal Code", controller: _postalCodeController),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "City", controller: _cityController),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "Address", controller: _addressController),
                    SizedBox(height: 8),
                    CustomTextFormField(hint: "Apartment,Suite, etc.", controller: _address1Controller),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "Order Summary",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (var edge in lines)
              ListTile(
                onTap: () {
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
                  "${edge['node']['cost']['amountPerQuantity']['currencyCode']} ${((edge['node']['quantity'] ?? 0) * (double.tryParse(edge['node']['cost']['amountPerQuantity']['amount']?.toString() ?? '0') ?? 0)).toStringAsFixed(2)}",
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
