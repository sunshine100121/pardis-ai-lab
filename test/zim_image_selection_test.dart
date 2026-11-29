import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/zim/zim_image_selection.dart';

void main() {
  test('six local images: two most relevant first, four on request', () {
    final html = '''
      <article>
        <img src="I/pear-tree.jpg" alt="درخت گلابی">
        <img src="I/pear-rust.jpg" alt="آفت زنگ برگ گلابی">
        <img src="I/pear-aphid.jpg" alt="شته آفت درخت گلابی">
        <img src="I/pear-leaf.jpg" alt="برگ درخت گلابی">
        <img src="I/pear-fruit.jpg" alt="میوه گلابی">
        <img src="I/pear-gallery.jpg" alt="گالری گیاهان">
      </article>
    ''';
    final result = ZimImageSelection.fromArticleHtml(html, 'آفت درخت گلابی');
    expect(result.foundCount, 6);
    expect(result.initial, hasLength(2));
    expect(result.more, hasLength(4));
    expect(result.initial.first.reference, 'I/pear-aphid.jpg');
    expect(result.initial.last.reference, 'I/pear-rust.jpg');
  });

  test('external URLs and repeated assets are not treated as local images', () {
    final result = ZimImageSelection.fromArticleHtml('''
      <img src="https://example.com/pear.jpg" alt="remote">
      <img src="//example.com/photo.png">
      <img src="data:image/png;base64,AAA">
      <img src="I/pear.jpg?width=200" alt="Pear">
      <img src="I/pear.jpg?width=800" alt="Pear">
      <img src="I/icon.png" alt="icon">
      <img src="I/pear.svg">
    ''', 'pear');
    expect(result.foundCount, 2);
    expect(result.initial.first.reference, 'I/pear.jpg');
    expect(result.more, isEmpty);
  });

  test('lazy image attributes and srcset stay in the offline archive', () {
    final result = ZimImageSelection.fromArticleHtml('''
      <img src="data:image/png;base64,AAA" data-src="I/pear-pest.jpg"
           alt="آفت گلابی">
      <img srcset="I/pear-leaf.webp 1x, I/pear-leaf-2x.webp 2x"
           alt="برگ گلابی">
    ''', 'آفت گلابی');
    expect(result.foundCount, 2);
    expect(result.initial.map((image) => image.reference).toSet(), {
      'I/pear-pest.jpg',
      'I/pear-leaf.webp',
    });
  });

  test('R06 Persian subjects select matching English photos, never unrelated ones', () {
    final result = ZimImageSelection.fromArticleHtml('''
      <article>
        <img src="I/mars-planet.jpg" alt="Mars planet surface">
        <img src="I/geranium-winter.jpg" alt="Geranium winter frost protection">
        <img src="I/site-logo.png" alt="Website logo">
        <img src="I/fig-tree.jpg" alt="Fig tree and fruit">
      </article>
    ''', 'محافظت از شمعدانی در زمستان');
    expect(result.foundCount, 4);
    expect(result.candidates.map((c) => c.reference), ['I/geranium-winter.jpg']);
    final fig = ZimImageSelection.fromArticleHtml('''
      <img src="I/mars-planet.jpg" alt="Mars planet">
      <img src="I/fig-tree.jpg" alt="Fig tree">
    ''', 'انجیر');
    expect(fig.candidates.map((c) => c.reference), ['I/fig-tree.jpg']);
    final missing = ZimImageSelection.fromArticleHtml(
      '<img src="I/mars-planet.jpg" alt="Mars planet">',
      'شمعدانی',
    );
    expect(missing.foundCount, 1);
    expect(missing.candidates, isEmpty);
  });

  test('missing pictures produce an empty gallery, not an invented image', () {
    final result = ZimImageSelection.fromArticleHtml(
      '<p>متن مربوط به بیماری درخت گلابی</p>',
      'گلابی',
    );
    expect(result.foundCount, 0);
    expect(result.initial, isEmpty);
    expect(result.more, isEmpty);
  });

  test('gallery is capped without changing the discovered count', () {
    final html = List.generate(
      12,
      (i) => '<img src="I/image-$i.webp" alt="درخت">',
    ).join();
    final result = ZimImageSelection.fromArticleHtml(html, 'درخت');
    expect(result.foundCount, 12);
    expect(result.candidates, hasLength(6));
    expect(result.initial, hasLength(2));
    expect(result.more, hasLength(4));
  });
}
