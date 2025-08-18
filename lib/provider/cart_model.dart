import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CartModel with ChangeNotifier {
  Map? _cart;

  static const double minGiftAmount = 50.0; // Minimum subtotal to qualify for gift

  int get count => _cart == null ? 0 : _cart!['totalQuantity'];
  Map? get cart => _cart;

  Future<void> getCart(BuildContext context, {int retryCount = 0}) async {
    const int maxRetries = 1; // Avoid infinite loops
    final client = GraphQLProvider.of(context).value;
    final prefs = await SharedPreferences.getInstance();

    // Get cartId from SharedPreferences
    String? cartId = prefs.getString('cart_id');

    // Create cart if not present
    if (cartId == null) {
      try {
        final result = await client.mutate(
          MutationOptions(
            document: gql(r'''
            mutation cartCreate {
              cartCreate {
                cart {
                  id
                  createdAt
                }
                userErrors { message field code }
              }
            }
          '''),
          ),
        );

        if (result.hasException) {
          debugPrint('Cart creation failed: ${result.exception.toString()}');
          return;
        }

        cartId = result.data?['cartCreate']?['cart']?['id'];
        if (cartId == null || cartId.isEmpty) {
          debugPrint('Cart creation returned null id');
          return;
        }

        await prefs.setString('cart_id', cartId);
      } catch (e) {
        debugPrint('Exception during cart creation: $e');
        return;
      }
    }

    // Fetch cart
    try {
      final result = await client.query(
        QueryOptions(
          document: gql(r"""
          query cart($cartId: ID!) {
            cart(id: $cartId) {
              id
              createdAt
              updatedAt
              totalQuantity
              cost {
                subtotalAmount {
                  amount
                  currencyCode
                }
              }
              lines(first: 50) {
                edges {
                  node {
                    id
                    quantity
                    cost {
                      amountPerQuantity {
                        amount
                        currencyCode
                      }
                    }
                    merchandise {
                      ... on ProductVariant {
                        id
                        title
                        image {
                          transformedSrc(maxWidth: 480, maxHeight: 480, crop: CENTER)
                          altText
                        }
                        metafield(namespace: "freegift", key: "minAmount") {
                          value
                        }
                        product {
                          id
                          title
                          handle
                          tags
                        }
                      }
                    }
                  }
                }
              }
              checkoutUrl
            }
          }
        """),
          variables: {'cartId': cartId},
          fetchPolicy: FetchPolicy.networkOnly, // always network to avoid cache miss
          errorPolicy: ErrorPolicy.all,
        ),
      );

      // Handle exceptions
      if (result.hasException) return;

      final cartData = result.data?['cart'];

      if (cartData == null && retryCount < maxRetries) {
        await prefs.remove('cart_id');
        if (context.mounted) {
          await getCart(context, retryCount: retryCount + 1);
        }
        return;
      }

      // Save cart data and notify listeners
      _cart = cartData;
      notifyListeners();
    } catch (e) {
      debugPrint('Exception while fetching cart: $e');
    }
  }


  Future<void> cartLinesAdd(BuildContext context, List<Map> lines) async {
    final client = GraphQLProvider.of(context).value;

    // Create cart if missing
    if (_cart == null) {
      final createResult = await client.mutate(
        MutationOptions(
          document: gql(r'''
            mutation {
              cartCreate {
                cart {
                  id
                  totalQuantity
                  createdAt
                }
                userErrors { message field code }
              }
            }
          '''),
        ),
      );

      if (createResult.hasException) return;

      final userErrors = createResult.data?['cartCreate']?['userErrors'] ?? [];
      if (userErrors.isNotEmpty) {
        debugPrint('cartCreate userErrors: $userErrors');
        return;
      }

      _cart = createResult.data?['cartCreate']?['cart'];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cart_id', _cart!['id']);
    }

    final result = await client.mutate(
      MutationOptions(
        document: gql(r'''
          mutation cartLinesAdd($cartId: ID!, $lines: [CartLineInput!]!) {
            cartLinesAdd(cartId: $cartId, lines: $lines) {
              cart {
                id
                totalQuantity
                cost { subtotalAmount { amount currencyCode } }
                lines(first: 50) {
                  edges {
                    node {
                      id
                      quantity
                      cost { amountPerQuantity { amount currencyCode } }
                      merchandise {
                        ... on ProductVariant {
                          id
                          title
                          metafield(namespace: "freegift", key: "minAmount") { value }
                          image { transformedSrc(maxWidth: 480, maxHeight: 480, crop: CENTER) altText }
                          product { id title handle tags }
                        }
                      }
                    }
                  }
                }
                checkoutUrl
              }
              userErrors { message field code }
            }
          }
        '''),
        variables: { 'cartId': _cart!['id'], 'lines': lines },
        fetchPolicy: FetchPolicy.networkOnly, // always network to avoid cache miss
      ),
    );

    if (result.hasException) return;

    final userErrors = result.data?['cartLinesAdd']?['userErrors'] ?? [];
    if (userErrors.isNotEmpty) {
      debugPrint('cartLinesAdd userErrors: $userErrors');
      return;
    }

    _cart = result.data?['cartLinesAdd']?['cart'];
    notifyListeners();
  }

  Future<void> cartLinesUpdate(BuildContext context, String lineItemId, int quantity) async {
    final client = GraphQLProvider.of(context).value;

    final result = await client.mutate(
      MutationOptions(
        document: gql(r'''
          mutation cartLinesUpdate ($cartId: ID!, $lines: [CartLineUpdateInput!]!) {
            cartLinesUpdate (cartId: $cartId, lines: $lines) {
              cart {
                id
                createdAt
                updatedAt
                totalQuantity
                cost { subtotalAmount { amount currencyCode } }
                lines (first: 50) {
                  edges {
                    node {
                      id
                      quantity
                      cost { amountPerQuantity { amount currencyCode } }
                      merchandise {
                        ... on ProductVariant {
                          id
                          title
                          metafield(namespace: "freegift", key: "minAmount") { value }
                          image {
                            transformedSrc(maxWidth: 480, maxHeight: 480, crop: CENTER)
                            altText
                          }
                          product { id title handle tags }
                        }
                      }
                    }
                  }
                }
                checkoutUrl
              }
              userErrors { code field message }
            }
          }
        '''),
        variables: {
          'cartId': _cart!['id'],
          'lines': [{ 'id': lineItemId, 'quantity': quantity }],
        },
        fetchPolicy: FetchPolicy.networkOnly, // always network to avoid cache miss
      ),
    );

    final userErrors = result.data?['cartLinesUpdate']?['userErrors'] ?? [];
    if (userErrors.isNotEmpty) {
      debugPrint('cartLinesUpdate userErrors: $userErrors');
      return;
    }

    _cart = result.data?['cartLinesUpdate']?['cart'];
    notifyListeners();
  }

  Future<void> cartLinesRemove(BuildContext context, List<String> lineItemIds) async {
    final client = GraphQLProvider.of(context).value;

    final result = await client.mutate(
      MutationOptions(
        document: gql(r'''
          mutation cartLinesRemove ($cartId: ID!, $lineIds: [ID!]!) {
            cartLinesRemove (cartId: $cartId, lineIds: $lineIds) {
              cart {
                id
                createdAt
                updatedAt
                totalQuantity
                cost { subtotalAmount { amount currencyCode } }
                lines (first: 50) {
                  edges {
                    node {
                      id
                      quantity
                      cost { amountPerQuantity { amount currencyCode } }
                      merchandise {
                        ... on ProductVariant {
                          id
                          title
                          metafield(namespace: "freegift", key: "minAmount") { value }
                          image {
                            transformedSrc(maxWidth: 480, maxHeight: 480, crop: CENTER)
                            altText
                          }
                          product { id title handle tags }
                        }
                      }
                    }
                  }
                }
                checkoutUrl
              }
              userErrors { code field message }
            }
          }
        '''),
        variables: { 'cartId': _cart!['id'], 'lineIds': lineItemIds },
        fetchPolicy: FetchPolicy.networkOnly, // always network to avoid cache miss
      ),
    );

    final userErrors = result.data?['cartLinesRemove']?['userErrors'] ?? [];
    if (userErrors.isNotEmpty) {
      debugPrint('cartLinesRemove userErrors: $userErrors');
      return;
    }

    _cart = result.data?['cartLinesRemove']?['cart'];
    notifyListeners();
  }

  Future<void> checkAndRemoveGifts(BuildContext context) async {
    final edges = List<Map>.from(cart?['lines']?['edges'] ?? []);

    // Compute subtotal of paid items only
    double paidSubtotal = 0.0;
    for (final e in edges) {
      final node = e['node'];
      final tags = List<String>.from(
        node['merchandise']?['product']?['tags'] ?? [],
      );
      final amt = double.tryParse(
        node['cost']?['amountPerQuantity']?['amount'] ?? '0.0',
      ) ?? 0.0;

      if (!tags.contains('freegift')) {
        paidSubtotal += amt * (node['quantity'] ?? 1);
      }
    }

    // Collect gift line IDs
    final giftLineIds = <String>[];
    for (final e in edges) {
      final node = e['node'];
      final tags = List<String>.from(
        node['merchandise']?['product']?['tags'] ?? [],
      );
      if (tags.contains('freegift')) {
        giftLineIds.add(node['id']);
      }
    }

    // Remove gift if below minimum amount
    if (paidSubtotal < minGiftAmount && giftLineIds.isNotEmpty) {
      await cartLinesRemove(context, giftLineIds);
      return;
    }

    // Ensure only one gift
    if (giftLineIds.length > 1) {
      await cartLinesRemove(context, giftLineIds.sublist(1));
    }
  }
}
