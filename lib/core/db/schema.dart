import 'package:powersync/powersync.dart';

const kSchema = Schema([
  Table('categories', [
    Column.text('user_id'),
    Column.text('name'),
    Column.integer('color_value'),
    Column.text('description'),
    Column.integer('sort_order'),
    Column.text('updated_at'),
  ]),
  Table('recordings', [
    Column.text('user_id'),
    Column.text('created_at'),
    Column.text('updated_at'),
    Column.text('audio_path'),
    Column.text('raw_transcript'),
    Column.text('status'),
  ]),
  Table('statements', [
    Column.text('recording_id'),
    Column.text('user_id'),
    Column.text('text'),
    Column.text('category_id'),
    Column.real('confidence'),
    Column.integer('user_confirmed'),
    Column.integer('order_index'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ]),
]);
