import 'package:blissbeauty/cart/cart.dart';
import 'package:blissbeauty/product/product_card.dart';
import 'package:blissbeauty/provider/cart_model.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:provider/provider.dart';

class ProductListPage extends StatefulWidget {
  const ProductListPage({super.key});

  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  final ScrollController _listViewController = ScrollController();
  List? _products;
  bool _paginationLoading = false;
  Map? _paginationInfo;

  Future<void> _getProducts({int limit = 12, String? after}) async {
    final client = GraphQLProvider.of(context).value;

    final result = await client.query(
      QueryOptions(
        document: gql(r"""
          query products($limit: Int $after: String) {
            products (
              first: $limit
              after: $after
            ) {
              edges { 
                node {
                  id
                  title
                  handle
                  featuredImage {
                    id
                    url (transform: { maxWidth: 480, maxHeight: 480, crop: CENTER} )
                    altText
                  }
                  images (first: 5) {
                    edges {
                      node {
                        transformedSrc(maxWidth: 480, maxHeight: 480, crop: CENTER)
                        altText
                      }
                    }
                  }
                  compareAtPriceRange {
                    minVariantPrice { amount currencyCode }
                    maxVariantPrice { amount currencyCode }
                  }
                  priceRange {
                    minVariantPrice { amount currencyCode }
                    maxVariantPrice { amount currencyCode }
                  }
                  metafields(identifiers: [
                    { namespace: "reviews" key: "rating" }
                    { namespace: "reviews" key: "rating_count" }
                  ]) {
                    type
                    namespace
                    key
                    value		
                  }
                }
              }
              pageInfo {
                endCursor
                hasNextPage
              }
            }
          }
        """),
        variables: {
          'limit': limit,
          'after': after,
        },
        fetchPolicy: FetchPolicy.networkOnly, // always network to avoid cache miss
      ),
    );

    if (kDebugMode) {
      print(result);
    }

    setState(() {
      if (after == null) {
        _products = result.data!['products']['edges'];
      } else {
        _products = [..._products!, ...result.data!['products']['edges']];
      }

      _paginationLoading = false;
      _paginationInfo = result.data!['products']['pageInfo'];
    });
  }

  @override
  void initState() {
    super.initState();
    // Don't call _getProducts() here
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_products == null) {
      _getProducts();
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Products'),
        actions: [
          IconButton(
              onPressed: () {
                Future.delayed(const Duration(milliseconds: 200)).then((_) => {
                  Navigator.of(context).push(MaterialPageRoute(builder: (context) => const CartPage()))
                });
              },
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.shopping_cart_outlined, semanticLabel: 'Cart',
                  ),
                  if (context.watch<CartModel>().count > 0)
                    Positioned(
                      top: 0,
                      right: -6,
                      child: CircleAvatar(
                        radius: 8,
                        backgroundColor: Colors.yellow.shade900,
                        child: Text(context.watch<CartModel>().count.toString(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),),
                      ),
                    )
                ],
              )
          ),
        ],
      ),
      body: _products == null
          ? const Center(child: CircularProgressIndicator())
          : _products!.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.sentiment_dissatisfied, size: 28, color: Colors.grey),
            SizedBox(height: 12),
            Text('No products found!'),
            SizedBox(height: 16),
          ],
        ),
      )
          : NotificationListener<ScrollEndNotification>(
        onNotification: (scrollEnd) {
          if (scrollEnd.metrics.atEdge) {
            bool isTop = scrollEnd.metrics.pixels == 0;
            if (isTop) return false;

            if (_paginationInfo != null && _paginationInfo!['hasNextPage']) {
              setState(() {
                _paginationLoading = true;
              });
              _getProducts(after: _paginationInfo!['endCursor']);
            }
          }
          return false;
        },
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _listViewController,
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 48),
                itemCount: _products!.length,
                itemBuilder: (context, index) {
                  final edge = _products![index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: ProductCard(product: edge['node']),
                  );
                },
              ),
            ),
            if (_paginationLoading) const LinearProgressIndicator(semanticsLabel: 'Loading'),
          ],
        ),
      ),
    );
  }
}
