import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const QsrHome(),
    ));

class QsrHome extends StatefulWidget {
  const QsrHome({super.key});
  @override
  State<QsrHome> createState() => _QsrHomeState();
}

class _QsrHomeState extends State<QsrHome> {
  final apiKey = '';
  late WebSocketChannel _channel;
  Timer? _backupTimer;

  final stocks = [
    {'ticker': 'MCD', 'name': "McDonald's", 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'YUM', 'name': 'Yum! Brands', 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'DPZ', 'name': "Domino's", 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'SBUX', 'name': 'Starbucks', 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'WEN', 'name': "Wendy's", 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'QSR', 'name': 'Burger King (RBI)', 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
    {'ticker': 'WING', 'name': 'Wingstop', 'price': 0.0, 'pc': 0.0, 'dp': 0.0, 'flash': false},
  ];

  @override
  void initState() {
    super.initState();
    _fetchQuotes();
    _connectSocket();
    // Backup poll every 10 seconds so prices always stay fresh
    _backupTimer = Timer.periodic(const Duration(seconds: 10), (_) => _fetchQuotes());
  }

  void _triggerFlash(Map<String, Object> stock) {
    stock['flash'] = true;
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => stock['flash'] = false);
    });
  }

  Future<void> _fetchQuotes() async {
    for (var s in stocks) {
      final url = Uri.https('finnhub.io', '/api/v1/quote', {
        'symbol': '${s['ticker']}',
        'token': apiKey,
      });
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final newPrice = (data['c'] as num?)?.toDouble() ?? 0.0;
        if (newPrice != s['price'] && (s['price'] as double) > 0) {
          _triggerFlash(s);
        }
        s['price'] = newPrice;
        s['pc'] = (data['pc'] as num?)?.toDouble() ?? 0.0;
        s['dp'] = (data['dp'] as num?)?.toDouble() ?? 0.0;
      }
    }
    if (mounted) setState(() {});
  }

  void _connectSocket() {
    _channel = WebSocketChannel.connect(
      Uri.parse('wss://ws.finnhub.io?token=$apiKey'),
    );

    for (var s in stocks) {
      _channel.sink.add(jsonEncode({'type': 'subscribe', 'symbol': s['ticker']}));
    }

    _channel.stream.listen((message) {
      final decoded = jsonDecode(message);
      if (decoded['type'] == 'trade' && decoded['data'] != null) {
        for (var trade in decoded['data']) {
          final symbol = trade['s'];
          final livePrice = (trade['p'] as num).toDouble();
          final stock = stocks.firstWhere((s) => s['ticker'] == symbol, orElse: () => {});
          if (stock.isNotEmpty && livePrice != stock['price']) {
            stock['price'] = livePrice;
            _triggerFlash(stock);
            final prevClose = stock['pc'] as double;
            if (prevClose > 0) {
              stock['dp'] = ((livePrice - prevClose) / prevClose) * 100;
            }
          }
        }
        if (mounted) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    _channel.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QSR Index • LIVE')),
      body: ListView.builder(
        itemCount: stocks.length,
        itemBuilder: (_, i) {
          final s = stocks[i];
          final dp = s['dp'] as double;
          final isFlashing = s['flash'] as bool;
          return ListTile(
            title: Text('${s['name']}'),
            subtitle: Text('${s['ticker']}'),
            trailing: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isFlashing ? Colors.white.withOpacity(0.15) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '\$${(s['price'] as double).toStringAsFixed(2)} (${dp >= 0 ? '+' : ''}${dp.toStringAsFixed(2)}%)',
                style: TextStyle(
                  color: dp >= 0 ? Colors.greenAccent : Colors.redAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}