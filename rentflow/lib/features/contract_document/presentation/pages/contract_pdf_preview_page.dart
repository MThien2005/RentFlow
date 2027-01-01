import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/entities/generated_contract_pdf.dart';

class ContractPdfPreviewPage extends StatefulWidget {
  const ContractPdfPreviewPage({
    required this.document,
    required this.contractId,
    super.key,
  });

  final GeneratedContractPdf document;
  final String contractId;

  @override
  State<ContractPdfPreviewPage> createState() => _ContractPdfPreviewPageState();
}

class _ContractPdfPreviewPageState extends State<ContractPdfPreviewPage> {
  bool _busy = false;

  String get _fileName => 'RentFlow-${widget.contractId}.pdf';

  Future<File> _writeTemporaryPdf() async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/$_fileName');
    await file.writeAsBytes(widget.document.bytes, flush: true);
    return file;
  }

  Future<void> _openPreview() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await _writeTemporaryPdf();
      final result = await OpenFilex.open(file.path, type: 'application/pdf');
      if (!mounted) return;
      if (result.type != ResultType.done) {
        _showMessage('Không thể mở PDF trên thiết bị: ${result.message}');
      }
    } catch (_) {
      if (mounted) _showMessage('Không thể tạo bản xem trước PDF trên thiết bị.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await _writeTemporaryPdf();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf', name: _fileName)],
          title: 'Hợp đồng RentFlow',
        ),
      );
    } catch (_) {
      if (mounted) _showMessage('Không thể chia sẻ PDF trên thiết bị.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Xem trước hợp đồng PDF'),
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.picture_as_pdf, size: 56, color: colors.primary),
                    const SizedBox(height: 16),
                    Text(
                      _fileName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${widget.document.pageCount} trang · ${widget.document.bytes.length} byte',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _busy ? null : _openPreview,
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Mở xem trước PDF'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _sharePdf,
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Chia sẻ / Lưu vào Tệp'),
                    ),
                    if (_busy) ...[
                      const SizedBox(height: 16),
                      const Center(child: CircularProgressIndicator()),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'PDF được tạo từ dữ liệu hợp đồng và lưu tạm trên thiết bị. RentFlow chưa tải tệp lên kho lưu trữ trực tuyến.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
