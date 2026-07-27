import 'dart:io';
import 'package:flutter/material.dart';
import '../models/scene.dart';
import '../models/card.dart';
import '../services/database_service.dart';
import 'card_detail_screen.dart';
import 'new_card_screen.dart';
import 'wordbook_list_screen.dart';
import 'glossary_list_screen.dart';

/// 场景标签页 - 三模块：卡片 / 单词本 / 术语库
class SceneTabsScreen extends StatefulWidget {
  final Scene scene;

  const SceneTabsScreen({super.key, required this.scene});

  @override
  State<SceneTabsScreen> createState() => _SceneTabsScreenState();
}

class _SceneTabsScreenState extends State<SceneTabsScreen>
    with SingleTickerProviderStateMixin {
  final _dbService = DatabaseService();
  late TabController _tabController;
  List<SceneCard> _cards = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadCards();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadCards() async {
    setState(() => _loading = true);
    final cards = await _dbService.getCards(widget.scene.id!);
    if (mounted) {
      setState(() {
        _cards = cards;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.scene.name),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.style), text: '卡片'),
            Tab(icon: Icon(Icons.menu_book), text: '单词本'),
            Tab(icon: Icon(Icons.bookmark), text: '术语库'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildCardsTab(theme),
          WordBookListScreen(scene: widget.scene),
          GlossaryListScreen(scene: widget.scene),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NewCardScreen(scene: widget.scene),
            ),
          );
          _loadCards();
        },
        icon: const Icon(Icons.camera_alt),
        label: const Text('拍照取词'),
      ),
    );
  }

  Widget _buildCardsTab(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_cards.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.credit_card_off,
                size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有卡片', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '点击下方按钮拍照，OCR 自动取词',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadCards,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _cards.length,
        itemBuilder: (context, index) {
          final card = _cards[index];
          return _SceneCardListItem(
            card: card,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CardDetailScreen(card: card),
                ),
              );
              _loadCards();
            },
            onDelete: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('删除卡片'),
                  content: Text('确定要删除 "${card.name}" 吗？\n该卡片下的所有取词也会被删除。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(ctx).colorScheme.error,
                      ),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              );
              if (confirm == true && card.id != null) {
                await _dbService.deleteCard(card.id!);
                _loadCards();
              }
            },
          );
        },
      ),
    );
  }
}

class _SceneCardListItem extends StatelessWidget {
  final SceneCard card;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SceneCardListItem({
    required this.card,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // 缩略图
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: card.imagePath != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(card.imagePath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.image,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      )
                    : Icon(
                        Icons.image,
                        color: theme.colorScheme.outline,
                      ),
              ),
              const SizedBox(width: 12),
              // 卡片名称和日期
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.createdAt,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // 删除按钮
              IconButton(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
