import 'package:flutter/material.dart';
import '../models/device_model.dart';

class TransferCard extends StatelessWidget {
  final TransferProgress progress;
  
  const TransferCard({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    bool isCompleted = progress.status == TransferStatus.completed;
    bool isFailed = progress.status == TransferStatus.failed;
    Color color = isCompleted ? Colors.green : (isFailed ? Colors.red : Colors.blue);
    
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [color.withAlpha(20), Colors.white],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withAlpha(40),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _getIcon(),
                color: color,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    progress.fileName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  if (!isCompleted && !isFailed) ...[
                    LinearProgressIndicator(
                      value: progress.progress,
                      backgroundColor: color.withAlpha(30),
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _getStatusText(),
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${(progress.transferredBytes / (1024 * 1024)).toStringAsFixed(2)} / ${(progress.totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIcon() {
    switch (progress.status) {
      case TransferStatus.completed: return Icons.check_circle;
      case TransferStatus.failed: return Icons.error;
      default: return Icons.import_export;
    }
  }

  String _getStatusText() {
    switch (progress.status) {
      case TransferStatus.completed: return 'Completed';
      case TransferStatus.failed: return 'Failed';
      default: return 'Transferring...';
    }
  }
}
