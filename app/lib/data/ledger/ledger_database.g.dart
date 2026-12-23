// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ledger_database.dart';

// ignore_for_file: type=lint
class Meta extends Table with TableInfo<Meta, MetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Meta(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (id = 1)',
  );
  static const VerificationMeta _schemaVersionMeta = const VerificationMeta(
    'schemaVersion',
  );
  late final GeneratedColumn<int> schemaVersion = GeneratedColumn<int>(
    'schema_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (schema_version >= 1)',
  );
  static const VerificationMeta _installIdMeta = const VerificationMeta(
    'installId',
  );
  late final GeneratedColumn<String> installId = GeneratedColumn<String>(
    'install_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _createdMsMeta = const VerificationMeta(
    'createdMs',
  );
  late final GeneratedColumn<int> createdMs = GeneratedColumn<int>(
    'created_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _startingCashKurusMeta = const VerificationMeta(
    'startingCashKurus',
  );
  late final GeneratedColumn<int> startingCashKurus = GeneratedColumn<int>(
    'starting_cash_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (starting_cash_kurus > 0)',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    schemaVersion,
    installId,
    createdMs,
    startingCashKurus,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('schema_version')) {
      context.handle(
        _schemaVersionMeta,
        schemaVersion.isAcceptableOrUnknown(
          data['schema_version']!,
          _schemaVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_schemaVersionMeta);
    }
    if (data.containsKey('install_id')) {
      context.handle(
        _installIdMeta,
        installId.isAcceptableOrUnknown(data['install_id']!, _installIdMeta),
      );
    } else if (isInserting) {
      context.missing(_installIdMeta);
    }
    if (data.containsKey('created_ms')) {
      context.handle(
        _createdMsMeta,
        createdMs.isAcceptableOrUnknown(data['created_ms']!, _createdMsMeta),
      );
    } else if (isInserting) {
      context.missing(_createdMsMeta);
    }
    if (data.containsKey('starting_cash_kurus')) {
      context.handle(
        _startingCashKurusMeta,
        startingCashKurus.isAcceptableOrUnknown(
          data['starting_cash_kurus']!,
          _startingCashKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_startingCashKurusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetaRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      schemaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}schema_version'],
      )!,
      installId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}install_id'],
      )!,
      createdMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_ms'],
      )!,
      startingCashKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starting_cash_kurus'],
      )!,
    );
  }

  @override
  Meta createAlias(String alias) {
    return Meta(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class MetaRow extends DataClass implements Insertable<MetaRow> {
  final int id;
  final int schemaVersion;

  /// = PRAGMA user_version
  final String installId;

  /// UUID v4
  final int createdMs;

  /// market time
  final int startingCashKurus;
  const MetaRow({
    required this.id,
    required this.schemaVersion,
    required this.installId,
    required this.createdMs,
    required this.startingCashKurus,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['schema_version'] = Variable<int>(schemaVersion);
    map['install_id'] = Variable<String>(installId);
    map['created_ms'] = Variable<int>(createdMs);
    map['starting_cash_kurus'] = Variable<int>(startingCashKurus);
    return map;
  }

  MetaCompanion toCompanion(bool nullToAbsent) {
    return MetaCompanion(
      id: Value(id),
      schemaVersion: Value(schemaVersion),
      installId: Value(installId),
      createdMs: Value(createdMs),
      startingCashKurus: Value(startingCashKurus),
    );
  }

  factory MetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetaRow(
      id: serializer.fromJson<int>(json['id']),
      schemaVersion: serializer.fromJson<int>(json['schema_version']),
      installId: serializer.fromJson<String>(json['install_id']),
      createdMs: serializer.fromJson<int>(json['created_ms']),
      startingCashKurus: serializer.fromJson<int>(json['starting_cash_kurus']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'schema_version': serializer.toJson<int>(schemaVersion),
      'install_id': serializer.toJson<String>(installId),
      'created_ms': serializer.toJson<int>(createdMs),
      'starting_cash_kurus': serializer.toJson<int>(startingCashKurus),
    };
  }

  MetaRow copyWith({
    int? id,
    int? schemaVersion,
    String? installId,
    int? createdMs,
    int? startingCashKurus,
  }) => MetaRow(
    id: id ?? this.id,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    installId: installId ?? this.installId,
    createdMs: createdMs ?? this.createdMs,
    startingCashKurus: startingCashKurus ?? this.startingCashKurus,
  );
  MetaRow copyWithCompanion(MetaCompanion data) {
    return MetaRow(
      id: data.id.present ? data.id.value : this.id,
      schemaVersion: data.schemaVersion.present
          ? data.schemaVersion.value
          : this.schemaVersion,
      installId: data.installId.present ? data.installId.value : this.installId,
      createdMs: data.createdMs.present ? data.createdMs.value : this.createdMs,
      startingCashKurus: data.startingCashKurus.present
          ? data.startingCashKurus.value
          : this.startingCashKurus,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetaRow(')
          ..write('id: $id, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('installId: $installId, ')
          ..write('createdMs: $createdMs, ')
          ..write('startingCashKurus: $startingCashKurus')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, schemaVersion, installId, createdMs, startingCashKurus);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetaRow &&
          other.id == this.id &&
          other.schemaVersion == this.schemaVersion &&
          other.installId == this.installId &&
          other.createdMs == this.createdMs &&
          other.startingCashKurus == this.startingCashKurus);
}

class MetaCompanion extends UpdateCompanion<MetaRow> {
  final Value<int> id;
  final Value<int> schemaVersion;
  final Value<String> installId;
  final Value<int> createdMs;
  final Value<int> startingCashKurus;
  const MetaCompanion({
    this.id = const Value.absent(),
    this.schemaVersion = const Value.absent(),
    this.installId = const Value.absent(),
    this.createdMs = const Value.absent(),
    this.startingCashKurus = const Value.absent(),
  });
  MetaCompanion.insert({
    this.id = const Value.absent(),
    required int schemaVersion,
    required String installId,
    required int createdMs,
    required int startingCashKurus,
  }) : schemaVersion = Value(schemaVersion),
       installId = Value(installId),
       createdMs = Value(createdMs),
       startingCashKurus = Value(startingCashKurus);
  static Insertable<MetaRow> custom({
    Expression<int>? id,
    Expression<int>? schemaVersion,
    Expression<String>? installId,
    Expression<int>? createdMs,
    Expression<int>? startingCashKurus,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (schemaVersion != null) 'schema_version': schemaVersion,
      if (installId != null) 'install_id': installId,
      if (createdMs != null) 'created_ms': createdMs,
      if (startingCashKurus != null) 'starting_cash_kurus': startingCashKurus,
    });
  }

  MetaCompanion copyWith({
    Value<int>? id,
    Value<int>? schemaVersion,
    Value<String>? installId,
    Value<int>? createdMs,
    Value<int>? startingCashKurus,
  }) {
    return MetaCompanion(
      id: id ?? this.id,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      installId: installId ?? this.installId,
      createdMs: createdMs ?? this.createdMs,
      startingCashKurus: startingCashKurus ?? this.startingCashKurus,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (schemaVersion.present) {
      map['schema_version'] = Variable<int>(schemaVersion.value);
    }
    if (installId.present) {
      map['install_id'] = Variable<String>(installId.value);
    }
    if (createdMs.present) {
      map['created_ms'] = Variable<int>(createdMs.value);
    }
    if (startingCashKurus.present) {
      map['starting_cash_kurus'] = Variable<int>(startingCashKurus.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaCompanion(')
          ..write('id: $id, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('installId: $installId, ')
          ..write('createdMs: $createdMs, ')
          ..write('startingCashKurus: $startingCashKurus')
          ..write(')'))
        .toString();
  }
}

class MarketCursor extends Table with TableInfo<MarketCursor, MarketCursorRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  MarketCursor(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (id = 1)',
  );
  static const VerificationMeta _appliedMsMeta = const VerificationMeta(
    'appliedMs',
  );
  late final GeneratedColumn<int> appliedMs = GeneratedColumn<int>(
    'applied_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [id, appliedMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'market_cursor';
  @override
  VerificationContext validateIntegrity(
    Insertable<MarketCursorRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('applied_ms')) {
      context.handle(
        _appliedMsMeta,
        appliedMs.isAcceptableOrUnknown(data['applied_ms']!, _appliedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_appliedMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MarketCursorRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MarketCursorRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      appliedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}applied_ms'],
      )!,
    );
  }

  @override
  MarketCursor createAlias(String alias) {
    return MarketCursor(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class MarketCursorRow extends DataClass implements Insertable<MarketCursorRow> {
  final int id;
  final int appliedMs;
  const MarketCursorRow({required this.id, required this.appliedMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['applied_ms'] = Variable<int>(appliedMs);
    return map;
  }

  MarketCursorCompanion toCompanion(bool nullToAbsent) {
    return MarketCursorCompanion(id: Value(id), appliedMs: Value(appliedMs));
  }

  factory MarketCursorRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MarketCursorRow(
      id: serializer.fromJson<int>(json['id']),
      appliedMs: serializer.fromJson<int>(json['applied_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'applied_ms': serializer.toJson<int>(appliedMs),
    };
  }

  MarketCursorRow copyWith({int? id, int? appliedMs}) => MarketCursorRow(
    id: id ?? this.id,
    appliedMs: appliedMs ?? this.appliedMs,
  );
  MarketCursorRow copyWithCompanion(MarketCursorCompanion data) {
    return MarketCursorRow(
      id: data.id.present ? data.id.value : this.id,
      appliedMs: data.appliedMs.present ? data.appliedMs.value : this.appliedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MarketCursorRow(')
          ..write('id: $id, ')
          ..write('appliedMs: $appliedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, appliedMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MarketCursorRow &&
          other.id == this.id &&
          other.appliedMs == this.appliedMs);
}

class MarketCursorCompanion extends UpdateCompanion<MarketCursorRow> {
  final Value<int> id;
  final Value<int> appliedMs;
  const MarketCursorCompanion({
    this.id = const Value.absent(),
    this.appliedMs = const Value.absent(),
  });
  MarketCursorCompanion.insert({
    this.id = const Value.absent(),
    required int appliedMs,
  }) : appliedMs = Value(appliedMs);
  static Insertable<MarketCursorRow> custom({
    Expression<int>? id,
    Expression<int>? appliedMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (appliedMs != null) 'applied_ms': appliedMs,
    });
  }

  MarketCursorCompanion copyWith({Value<int>? id, Value<int>? appliedMs}) {
    return MarketCursorCompanion(
      id: id ?? this.id,
      appliedMs: appliedMs ?? this.appliedMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (appliedMs.present) {
      map['applied_ms'] = Variable<int>(appliedMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MarketCursorCompanion(')
          ..write('id: $id, ')
          ..write('appliedMs: $appliedMs')
          ..write(')'))
        .toString();
  }
}

class StopOrders extends Table with TableInfo<StopOrders, StopOrderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  StopOrders(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _clientOrderIdMeta = const VerificationMeta(
    'clientOrderId',
  );
  late final GeneratedColumn<String> clientOrderId = GeneratedColumn<String>(
    'client_order_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _instrumentIdMeta = const VerificationMeta(
    'instrumentId',
  );
  late final GeneratedColumn<String> instrumentId = GeneratedColumn<String>(
    'instrument_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  late final GeneratedColumn<int> qty = GeneratedColumn<int>(
    'qty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (qty > 0)',
  );
  static const VerificationMeta _triggerPriceKurusMeta = const VerificationMeta(
    'triggerPriceKurus',
  );
  late final GeneratedColumn<int> triggerPriceKurus = GeneratedColumn<int>(
    'trigger_price_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (trigger_price_kurus > 0)',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (status IN (\'active\', \'triggered\', \'cancelled\', \'void\'))',
  );
  static const VerificationMeta _createdMsMeta = const VerificationMeta(
    'createdMs',
  );
  late final GeneratedColumn<int> createdMs = GeneratedColumn<int>(
    'created_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _closedMsMeta = const VerificationMeta(
    'closedMs',
  );
  late final GeneratedColumn<int> closedMs = GeneratedColumn<int>(
    'closed_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    clientOrderId,
    instrumentId,
    qty,
    triggerPriceKurus,
    status,
    createdMs,
    closedMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stop_orders';
  @override
  VerificationContext validateIntegrity(
    Insertable<StopOrderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('client_order_id')) {
      context.handle(
        _clientOrderIdMeta,
        clientOrderId.isAcceptableOrUnknown(
          data['client_order_id']!,
          _clientOrderIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_clientOrderIdMeta);
    }
    if (data.containsKey('instrument_id')) {
      context.handle(
        _instrumentIdMeta,
        instrumentId.isAcceptableOrUnknown(
          data['instrument_id']!,
          _instrumentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_instrumentIdMeta);
    }
    if (data.containsKey('qty')) {
      context.handle(
        _qtyMeta,
        qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta),
      );
    } else if (isInserting) {
      context.missing(_qtyMeta);
    }
    if (data.containsKey('trigger_price_kurus')) {
      context.handle(
        _triggerPriceKurusMeta,
        triggerPriceKurus.isAcceptableOrUnknown(
          data['trigger_price_kurus']!,
          _triggerPriceKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_triggerPriceKurusMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_ms')) {
      context.handle(
        _createdMsMeta,
        createdMs.isAcceptableOrUnknown(data['created_ms']!, _createdMsMeta),
      );
    } else if (isInserting) {
      context.missing(_createdMsMeta);
    }
    if (data.containsKey('closed_ms')) {
      context.handle(
        _closedMsMeta,
        closedMs.isAcceptableOrUnknown(data['closed_ms']!, _closedMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StopOrderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StopOrderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      clientOrderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_order_id'],
      )!,
      instrumentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument_id'],
      )!,
      qty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}qty'],
      )!,
      triggerPriceKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trigger_price_kurus'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_ms'],
      )!,
      closedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}closed_ms'],
      ),
    );
  }

  @override
  StopOrders createAlias(String alias) {
    return StopOrders(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK ((status = \'active\') = (closed_ms IS NULL))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class StopOrderRow extends DataClass implements Insertable<StopOrderRow> {
  final int id;
  final String clientOrderId;
  final String instrumentId;

  /// stocks only
  final int qty;
  final int triggerPriceKurus;
  final String status;
  final int createdMs;
  final int? closedMs;
  const StopOrderRow({
    required this.id,
    required this.clientOrderId,
    required this.instrumentId,
    required this.qty,
    required this.triggerPriceKurus,
    required this.status,
    required this.createdMs,
    this.closedMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['client_order_id'] = Variable<String>(clientOrderId);
    map['instrument_id'] = Variable<String>(instrumentId);
    map['qty'] = Variable<int>(qty);
    map['trigger_price_kurus'] = Variable<int>(triggerPriceKurus);
    map['status'] = Variable<String>(status);
    map['created_ms'] = Variable<int>(createdMs);
    if (!nullToAbsent || closedMs != null) {
      map['closed_ms'] = Variable<int>(closedMs);
    }
    return map;
  }

  StopOrdersCompanion toCompanion(bool nullToAbsent) {
    return StopOrdersCompanion(
      id: Value(id),
      clientOrderId: Value(clientOrderId),
      instrumentId: Value(instrumentId),
      qty: Value(qty),
      triggerPriceKurus: Value(triggerPriceKurus),
      status: Value(status),
      createdMs: Value(createdMs),
      closedMs: closedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(closedMs),
    );
  }

  factory StopOrderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StopOrderRow(
      id: serializer.fromJson<int>(json['id']),
      clientOrderId: serializer.fromJson<String>(json['client_order_id']),
      instrumentId: serializer.fromJson<String>(json['instrument_id']),
      qty: serializer.fromJson<int>(json['qty']),
      triggerPriceKurus: serializer.fromJson<int>(json['trigger_price_kurus']),
      status: serializer.fromJson<String>(json['status']),
      createdMs: serializer.fromJson<int>(json['created_ms']),
      closedMs: serializer.fromJson<int?>(json['closed_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'client_order_id': serializer.toJson<String>(clientOrderId),
      'instrument_id': serializer.toJson<String>(instrumentId),
      'qty': serializer.toJson<int>(qty),
      'trigger_price_kurus': serializer.toJson<int>(triggerPriceKurus),
      'status': serializer.toJson<String>(status),
      'created_ms': serializer.toJson<int>(createdMs),
      'closed_ms': serializer.toJson<int?>(closedMs),
    };
  }

  StopOrderRow copyWith({
    int? id,
    String? clientOrderId,
    String? instrumentId,
    int? qty,
    int? triggerPriceKurus,
    String? status,
    int? createdMs,
    Value<int?> closedMs = const Value.absent(),
  }) => StopOrderRow(
    id: id ?? this.id,
    clientOrderId: clientOrderId ?? this.clientOrderId,
    instrumentId: instrumentId ?? this.instrumentId,
    qty: qty ?? this.qty,
    triggerPriceKurus: triggerPriceKurus ?? this.triggerPriceKurus,
    status: status ?? this.status,
    createdMs: createdMs ?? this.createdMs,
    closedMs: closedMs.present ? closedMs.value : this.closedMs,
  );
  StopOrderRow copyWithCompanion(StopOrdersCompanion data) {
    return StopOrderRow(
      id: data.id.present ? data.id.value : this.id,
      clientOrderId: data.clientOrderId.present
          ? data.clientOrderId.value
          : this.clientOrderId,
      instrumentId: data.instrumentId.present
          ? data.instrumentId.value
          : this.instrumentId,
      qty: data.qty.present ? data.qty.value : this.qty,
      triggerPriceKurus: data.triggerPriceKurus.present
          ? data.triggerPriceKurus.value
          : this.triggerPriceKurus,
      status: data.status.present ? data.status.value : this.status,
      createdMs: data.createdMs.present ? data.createdMs.value : this.createdMs,
      closedMs: data.closedMs.present ? data.closedMs.value : this.closedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StopOrderRow(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('instrumentId: $instrumentId, ')
          ..write('qty: $qty, ')
          ..write('triggerPriceKurus: $triggerPriceKurus, ')
          ..write('status: $status, ')
          ..write('createdMs: $createdMs, ')
          ..write('closedMs: $closedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    clientOrderId,
    instrumentId,
    qty,
    triggerPriceKurus,
    status,
    createdMs,
    closedMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StopOrderRow &&
          other.id == this.id &&
          other.clientOrderId == this.clientOrderId &&
          other.instrumentId == this.instrumentId &&
          other.qty == this.qty &&
          other.triggerPriceKurus == this.triggerPriceKurus &&
          other.status == this.status &&
          other.createdMs == this.createdMs &&
          other.closedMs == this.closedMs);
}

class StopOrdersCompanion extends UpdateCompanion<StopOrderRow> {
  final Value<int> id;
  final Value<String> clientOrderId;
  final Value<String> instrumentId;
  final Value<int> qty;
  final Value<int> triggerPriceKurus;
  final Value<String> status;
  final Value<int> createdMs;
  final Value<int?> closedMs;
  const StopOrdersCompanion({
    this.id = const Value.absent(),
    this.clientOrderId = const Value.absent(),
    this.instrumentId = const Value.absent(),
    this.qty = const Value.absent(),
    this.triggerPriceKurus = const Value.absent(),
    this.status = const Value.absent(),
    this.createdMs = const Value.absent(),
    this.closedMs = const Value.absent(),
  });
  StopOrdersCompanion.insert({
    this.id = const Value.absent(),
    required String clientOrderId,
    required String instrumentId,
    required int qty,
    required int triggerPriceKurus,
    required String status,
    required int createdMs,
    this.closedMs = const Value.absent(),
  }) : clientOrderId = Value(clientOrderId),
       instrumentId = Value(instrumentId),
       qty = Value(qty),
       triggerPriceKurus = Value(triggerPriceKurus),
       status = Value(status),
       createdMs = Value(createdMs);
  static Insertable<StopOrderRow> custom({
    Expression<int>? id,
    Expression<String>? clientOrderId,
    Expression<String>? instrumentId,
    Expression<int>? qty,
    Expression<int>? triggerPriceKurus,
    Expression<String>? status,
    Expression<int>? createdMs,
    Expression<int>? closedMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (clientOrderId != null) 'client_order_id': clientOrderId,
      if (instrumentId != null) 'instrument_id': instrumentId,
      if (qty != null) 'qty': qty,
      if (triggerPriceKurus != null) 'trigger_price_kurus': triggerPriceKurus,
      if (status != null) 'status': status,
      if (createdMs != null) 'created_ms': createdMs,
      if (closedMs != null) 'closed_ms': closedMs,
    });
  }

  StopOrdersCompanion copyWith({
    Value<int>? id,
    Value<String>? clientOrderId,
    Value<String>? instrumentId,
    Value<int>? qty,
    Value<int>? triggerPriceKurus,
    Value<String>? status,
    Value<int>? createdMs,
    Value<int?>? closedMs,
  }) {
    return StopOrdersCompanion(
      id: id ?? this.id,
      clientOrderId: clientOrderId ?? this.clientOrderId,
      instrumentId: instrumentId ?? this.instrumentId,
      qty: qty ?? this.qty,
      triggerPriceKurus: triggerPriceKurus ?? this.triggerPriceKurus,
      status: status ?? this.status,
      createdMs: createdMs ?? this.createdMs,
      closedMs: closedMs ?? this.closedMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (clientOrderId.present) {
      map['client_order_id'] = Variable<String>(clientOrderId.value);
    }
    if (instrumentId.present) {
      map['instrument_id'] = Variable<String>(instrumentId.value);
    }
    if (qty.present) {
      map['qty'] = Variable<int>(qty.value);
    }
    if (triggerPriceKurus.present) {
      map['trigger_price_kurus'] = Variable<int>(triggerPriceKurus.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdMs.present) {
      map['created_ms'] = Variable<int>(createdMs.value);
    }
    if (closedMs.present) {
      map['closed_ms'] = Variable<int>(closedMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StopOrdersCompanion(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('instrumentId: $instrumentId, ')
          ..write('qty: $qty, ')
          ..write('triggerPriceKurus: $triggerPriceKurus, ')
          ..write('status: $status, ')
          ..write('createdMs: $createdMs, ')
          ..write('closedMs: $closedMs')
          ..write(')'))
        .toString();
  }
}

class FundOrders extends Table with TableInfo<FundOrders, FundOrderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  FundOrders(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _clientOrderIdMeta = const VerificationMeta(
    'clientOrderId',
  );
  late final GeneratedColumn<String> clientOrderId = GeneratedColumn<String>(
    'client_order_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _fundIdMeta = const VerificationMeta('fundId');
  late final GeneratedColumn<String> fundId = GeneratedColumn<String>(
    'fund_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _sideMeta = const VerificationMeta('side');
  late final GeneratedColumn<String> side = GeneratedColumn<String>(
    'side',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (side IN (\'buy\', \'sell\'))',
  );
  static const VerificationMeta _amountKurusMeta = const VerificationMeta(
    'amountKurus',
  );
  late final GeneratedColumn<int> amountKurus = GeneratedColumn<int>(
    'amount_kurus',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (amount_kurus > 0)',
  );
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  late final GeneratedColumn<int> qty = GeneratedColumn<int>(
    'qty',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (qty > 0)',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (status IN (\'pending\', \'filled\', \'cancelled\', \'void\'))',
  );
  static const VerificationMeta _createdMsMeta = const VerificationMeta(
    'createdMs',
  );
  late final GeneratedColumn<int> createdMs = GeneratedColumn<int>(
    'created_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _closedMsMeta = const VerificationMeta(
    'closedMs',
  );
  late final GeneratedColumn<int> closedMs = GeneratedColumn<int>(
    'closed_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    clientOrderId,
    fundId,
    side,
    amountKurus,
    qty,
    status,
    createdMs,
    closedMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'fund_orders';
  @override
  VerificationContext validateIntegrity(
    Insertable<FundOrderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('client_order_id')) {
      context.handle(
        _clientOrderIdMeta,
        clientOrderId.isAcceptableOrUnknown(
          data['client_order_id']!,
          _clientOrderIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_clientOrderIdMeta);
    }
    if (data.containsKey('fund_id')) {
      context.handle(
        _fundIdMeta,
        fundId.isAcceptableOrUnknown(data['fund_id']!, _fundIdMeta),
      );
    } else if (isInserting) {
      context.missing(_fundIdMeta);
    }
    if (data.containsKey('side')) {
      context.handle(
        _sideMeta,
        side.isAcceptableOrUnknown(data['side']!, _sideMeta),
      );
    } else if (isInserting) {
      context.missing(_sideMeta);
    }
    if (data.containsKey('amount_kurus')) {
      context.handle(
        _amountKurusMeta,
        amountKurus.isAcceptableOrUnknown(
          data['amount_kurus']!,
          _amountKurusMeta,
        ),
      );
    }
    if (data.containsKey('qty')) {
      context.handle(
        _qtyMeta,
        qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_ms')) {
      context.handle(
        _createdMsMeta,
        createdMs.isAcceptableOrUnknown(data['created_ms']!, _createdMsMeta),
      );
    } else if (isInserting) {
      context.missing(_createdMsMeta);
    }
    if (data.containsKey('closed_ms')) {
      context.handle(
        _closedMsMeta,
        closedMs.isAcceptableOrUnknown(data['closed_ms']!, _closedMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FundOrderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FundOrderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      clientOrderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_order_id'],
      )!,
      fundId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fund_id'],
      )!,
      side: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}side'],
      )!,
      amountKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_kurus'],
      ),
      qty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}qty'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_ms'],
      )!,
      closedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}closed_ms'],
      ),
    );
  }

  @override
  FundOrders createAlias(String alias) {
    return FundOrders(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK ((side = \'buy\') = (amount_kurus IS NOT NULL))',
    'CHECK ((side = \'sell\') = (qty IS NOT NULL))',
    'CHECK ((status = \'pending\') = (closed_ms IS NULL))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class FundOrderRow extends DataClass implements Insertable<FundOrderRow> {
  final int id;
  final String clientOrderId;
  final String fundId;
  final String side;
  final int? amountKurus;

  /// buy: gross amount
  final int? qty;

  /// sell: micro-units
  final String status;
  final int createdMs;
  final int? closedMs;
  const FundOrderRow({
    required this.id,
    required this.clientOrderId,
    required this.fundId,
    required this.side,
    this.amountKurus,
    this.qty,
    required this.status,
    required this.createdMs,
    this.closedMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['client_order_id'] = Variable<String>(clientOrderId);
    map['fund_id'] = Variable<String>(fundId);
    map['side'] = Variable<String>(side);
    if (!nullToAbsent || amountKurus != null) {
      map['amount_kurus'] = Variable<int>(amountKurus);
    }
    if (!nullToAbsent || qty != null) {
      map['qty'] = Variable<int>(qty);
    }
    map['status'] = Variable<String>(status);
    map['created_ms'] = Variable<int>(createdMs);
    if (!nullToAbsent || closedMs != null) {
      map['closed_ms'] = Variable<int>(closedMs);
    }
    return map;
  }

  FundOrdersCompanion toCompanion(bool nullToAbsent) {
    return FundOrdersCompanion(
      id: Value(id),
      clientOrderId: Value(clientOrderId),
      fundId: Value(fundId),
      side: Value(side),
      amountKurus: amountKurus == null && nullToAbsent
          ? const Value.absent()
          : Value(amountKurus),
      qty: qty == null && nullToAbsent ? const Value.absent() : Value(qty),
      status: Value(status),
      createdMs: Value(createdMs),
      closedMs: closedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(closedMs),
    );
  }

  factory FundOrderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FundOrderRow(
      id: serializer.fromJson<int>(json['id']),
      clientOrderId: serializer.fromJson<String>(json['client_order_id']),
      fundId: serializer.fromJson<String>(json['fund_id']),
      side: serializer.fromJson<String>(json['side']),
      amountKurus: serializer.fromJson<int?>(json['amount_kurus']),
      qty: serializer.fromJson<int?>(json['qty']),
      status: serializer.fromJson<String>(json['status']),
      createdMs: serializer.fromJson<int>(json['created_ms']),
      closedMs: serializer.fromJson<int?>(json['closed_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'client_order_id': serializer.toJson<String>(clientOrderId),
      'fund_id': serializer.toJson<String>(fundId),
      'side': serializer.toJson<String>(side),
      'amount_kurus': serializer.toJson<int?>(amountKurus),
      'qty': serializer.toJson<int?>(qty),
      'status': serializer.toJson<String>(status),
      'created_ms': serializer.toJson<int>(createdMs),
      'closed_ms': serializer.toJson<int?>(closedMs),
    };
  }

  FundOrderRow copyWith({
    int? id,
    String? clientOrderId,
    String? fundId,
    String? side,
    Value<int?> amountKurus = const Value.absent(),
    Value<int?> qty = const Value.absent(),
    String? status,
    int? createdMs,
    Value<int?> closedMs = const Value.absent(),
  }) => FundOrderRow(
    id: id ?? this.id,
    clientOrderId: clientOrderId ?? this.clientOrderId,
    fundId: fundId ?? this.fundId,
    side: side ?? this.side,
    amountKurus: amountKurus.present ? amountKurus.value : this.amountKurus,
    qty: qty.present ? qty.value : this.qty,
    status: status ?? this.status,
    createdMs: createdMs ?? this.createdMs,
    closedMs: closedMs.present ? closedMs.value : this.closedMs,
  );
  FundOrderRow copyWithCompanion(FundOrdersCompanion data) {
    return FundOrderRow(
      id: data.id.present ? data.id.value : this.id,
      clientOrderId: data.clientOrderId.present
          ? data.clientOrderId.value
          : this.clientOrderId,
      fundId: data.fundId.present ? data.fundId.value : this.fundId,
      side: data.side.present ? data.side.value : this.side,
      amountKurus: data.amountKurus.present
          ? data.amountKurus.value
          : this.amountKurus,
      qty: data.qty.present ? data.qty.value : this.qty,
      status: data.status.present ? data.status.value : this.status,
      createdMs: data.createdMs.present ? data.createdMs.value : this.createdMs,
      closedMs: data.closedMs.present ? data.closedMs.value : this.closedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FundOrderRow(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('fundId: $fundId, ')
          ..write('side: $side, ')
          ..write('amountKurus: $amountKurus, ')
          ..write('qty: $qty, ')
          ..write('status: $status, ')
          ..write('createdMs: $createdMs, ')
          ..write('closedMs: $closedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    clientOrderId,
    fundId,
    side,
    amountKurus,
    qty,
    status,
    createdMs,
    closedMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FundOrderRow &&
          other.id == this.id &&
          other.clientOrderId == this.clientOrderId &&
          other.fundId == this.fundId &&
          other.side == this.side &&
          other.amountKurus == this.amountKurus &&
          other.qty == this.qty &&
          other.status == this.status &&
          other.createdMs == this.createdMs &&
          other.closedMs == this.closedMs);
}

class FundOrdersCompanion extends UpdateCompanion<FundOrderRow> {
  final Value<int> id;
  final Value<String> clientOrderId;
  final Value<String> fundId;
  final Value<String> side;
  final Value<int?> amountKurus;
  final Value<int?> qty;
  final Value<String> status;
  final Value<int> createdMs;
  final Value<int?> closedMs;
  const FundOrdersCompanion({
    this.id = const Value.absent(),
    this.clientOrderId = const Value.absent(),
    this.fundId = const Value.absent(),
    this.side = const Value.absent(),
    this.amountKurus = const Value.absent(),
    this.qty = const Value.absent(),
    this.status = const Value.absent(),
    this.createdMs = const Value.absent(),
    this.closedMs = const Value.absent(),
  });
  FundOrdersCompanion.insert({
    this.id = const Value.absent(),
    required String clientOrderId,
    required String fundId,
    required String side,
    this.amountKurus = const Value.absent(),
    this.qty = const Value.absent(),
    required String status,
    required int createdMs,
    this.closedMs = const Value.absent(),
  }) : clientOrderId = Value(clientOrderId),
       fundId = Value(fundId),
       side = Value(side),
       status = Value(status),
       createdMs = Value(createdMs);
  static Insertable<FundOrderRow> custom({
    Expression<int>? id,
    Expression<String>? clientOrderId,
    Expression<String>? fundId,
    Expression<String>? side,
    Expression<int>? amountKurus,
    Expression<int>? qty,
    Expression<String>? status,
    Expression<int>? createdMs,
    Expression<int>? closedMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (clientOrderId != null) 'client_order_id': clientOrderId,
      if (fundId != null) 'fund_id': fundId,
      if (side != null) 'side': side,
      if (amountKurus != null) 'amount_kurus': amountKurus,
      if (qty != null) 'qty': qty,
      if (status != null) 'status': status,
      if (createdMs != null) 'created_ms': createdMs,
      if (closedMs != null) 'closed_ms': closedMs,
    });
  }

  FundOrdersCompanion copyWith({
    Value<int>? id,
    Value<String>? clientOrderId,
    Value<String>? fundId,
    Value<String>? side,
    Value<int?>? amountKurus,
    Value<int?>? qty,
    Value<String>? status,
    Value<int>? createdMs,
    Value<int?>? closedMs,
  }) {
    return FundOrdersCompanion(
      id: id ?? this.id,
      clientOrderId: clientOrderId ?? this.clientOrderId,
      fundId: fundId ?? this.fundId,
      side: side ?? this.side,
      amountKurus: amountKurus ?? this.amountKurus,
      qty: qty ?? this.qty,
      status: status ?? this.status,
      createdMs: createdMs ?? this.createdMs,
      closedMs: closedMs ?? this.closedMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (clientOrderId.present) {
      map['client_order_id'] = Variable<String>(clientOrderId.value);
    }
    if (fundId.present) {
      map['fund_id'] = Variable<String>(fundId.value);
    }
    if (side.present) {
      map['side'] = Variable<String>(side.value);
    }
    if (amountKurus.present) {
      map['amount_kurus'] = Variable<int>(amountKurus.value);
    }
    if (qty.present) {
      map['qty'] = Variable<int>(qty.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdMs.present) {
      map['created_ms'] = Variable<int>(createdMs.value);
    }
    if (closedMs.present) {
      map['closed_ms'] = Variable<int>(closedMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FundOrdersCompanion(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('fundId: $fundId, ')
          ..write('side: $side, ')
          ..write('amountKurus: $amountKurus, ')
          ..write('qty: $qty, ')
          ..write('status: $status, ')
          ..write('createdMs: $createdMs, ')
          ..write('closedMs: $closedMs')
          ..write(')'))
        .toString();
  }
}

class Trades extends Table with TableInfo<Trades, TradeRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Trades(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _clientOrderIdMeta = const VerificationMeta(
    'clientOrderId',
  );
  late final GeneratedColumn<String> clientOrderId = GeneratedColumn<String>(
    'client_order_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _timeMsMeta = const VerificationMeta('timeMs');
  late final GeneratedColumn<int> timeMs = GeneratedColumn<int>(
    'time_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _instrumentKindMeta = const VerificationMeta(
    'instrumentKind',
  );
  late final GeneratedColumn<String> instrumentKind = GeneratedColumn<String>(
    'instrument_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (instrument_kind IN (\'stock\', \'fund\'))',
  );
  static const VerificationMeta _instrumentIdMeta = const VerificationMeta(
    'instrumentId',
  );
  late final GeneratedColumn<String> instrumentId = GeneratedColumn<String>(
    'instrument_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _sideMeta = const VerificationMeta('side');
  late final GeneratedColumn<String> side = GeneratedColumn<String>(
    'side',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (side IN (\'buy\', \'sell\'))',
  );
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  late final GeneratedColumn<int> qty = GeneratedColumn<int>(
    'qty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (qty > 0)',
  );
  static const VerificationMeta _priceKurusMeta = const VerificationMeta(
    'priceKurus',
  );
  late final GeneratedColumn<int> priceKurus = GeneratedColumn<int>(
    'price_kurus',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (price_kurus > 0)',
  );
  static const VerificationMeta _navE4Meta = const VerificationMeta('navE4');
  late final GeneratedColumn<int> navE4 = GeneratedColumn<int>(
    'nav_e4',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (nav_e4 > 0)',
  );
  static const VerificationMeta _grossKurusMeta = const VerificationMeta(
    'grossKurus',
  );
  late final GeneratedColumn<int> grossKurus = GeneratedColumn<int>(
    'gross_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (gross_kurus > 0)',
  );
  static const VerificationMeta _commissionKurusMeta = const VerificationMeta(
    'commissionKurus',
  );
  late final GeneratedColumn<int> commissionKurus = GeneratedColumn<int>(
    'commission_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (commission_kurus >= 0)',
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (source IN (\'user\', \'stop_loss\'))',
  );
  static const VerificationMeta _stopOrderIdMeta = const VerificationMeta(
    'stopOrderId',
  );
  late final GeneratedColumn<int> stopOrderId = GeneratedColumn<int>(
    'stop_order_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'UNIQUE REFERENCES stop_orders(id)',
  );
  static const VerificationMeta _fundOrderIdMeta = const VerificationMeta(
    'fundOrderId',
  );
  late final GeneratedColumn<int> fundOrderId = GeneratedColumn<int>(
    'fund_order_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'UNIQUE REFERENCES fund_orders(id)',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    clientOrderId,
    timeMs,
    instrumentKind,
    instrumentId,
    side,
    qty,
    priceKurus,
    navE4,
    grossKurus,
    commissionKurus,
    source,
    stopOrderId,
    fundOrderId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'trades';
  @override
  VerificationContext validateIntegrity(
    Insertable<TradeRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('client_order_id')) {
      context.handle(
        _clientOrderIdMeta,
        clientOrderId.isAcceptableOrUnknown(
          data['client_order_id']!,
          _clientOrderIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_clientOrderIdMeta);
    }
    if (data.containsKey('time_ms')) {
      context.handle(
        _timeMsMeta,
        timeMs.isAcceptableOrUnknown(data['time_ms']!, _timeMsMeta),
      );
    } else if (isInserting) {
      context.missing(_timeMsMeta);
    }
    if (data.containsKey('instrument_kind')) {
      context.handle(
        _instrumentKindMeta,
        instrumentKind.isAcceptableOrUnknown(
          data['instrument_kind']!,
          _instrumentKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_instrumentKindMeta);
    }
    if (data.containsKey('instrument_id')) {
      context.handle(
        _instrumentIdMeta,
        instrumentId.isAcceptableOrUnknown(
          data['instrument_id']!,
          _instrumentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_instrumentIdMeta);
    }
    if (data.containsKey('side')) {
      context.handle(
        _sideMeta,
        side.isAcceptableOrUnknown(data['side']!, _sideMeta),
      );
    } else if (isInserting) {
      context.missing(_sideMeta);
    }
    if (data.containsKey('qty')) {
      context.handle(
        _qtyMeta,
        qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta),
      );
    } else if (isInserting) {
      context.missing(_qtyMeta);
    }
    if (data.containsKey('price_kurus')) {
      context.handle(
        _priceKurusMeta,
        priceKurus.isAcceptableOrUnknown(data['price_kurus']!, _priceKurusMeta),
      );
    }
    if (data.containsKey('nav_e4')) {
      context.handle(
        _navE4Meta,
        navE4.isAcceptableOrUnknown(data['nav_e4']!, _navE4Meta),
      );
    }
    if (data.containsKey('gross_kurus')) {
      context.handle(
        _grossKurusMeta,
        grossKurus.isAcceptableOrUnknown(data['gross_kurus']!, _grossKurusMeta),
      );
    } else if (isInserting) {
      context.missing(_grossKurusMeta);
    }
    if (data.containsKey('commission_kurus')) {
      context.handle(
        _commissionKurusMeta,
        commissionKurus.isAcceptableOrUnknown(
          data['commission_kurus']!,
          _commissionKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_commissionKurusMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('stop_order_id')) {
      context.handle(
        _stopOrderIdMeta,
        stopOrderId.isAcceptableOrUnknown(
          data['stop_order_id']!,
          _stopOrderIdMeta,
        ),
      );
    }
    if (data.containsKey('fund_order_id')) {
      context.handle(
        _fundOrderIdMeta,
        fundOrderId.isAcceptableOrUnknown(
          data['fund_order_id']!,
          _fundOrderIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TradeRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TradeRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      clientOrderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_order_id'],
      )!,
      timeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}time_ms'],
      )!,
      instrumentKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument_kind'],
      )!,
      instrumentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument_id'],
      )!,
      side: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}side'],
      )!,
      qty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}qty'],
      )!,
      priceKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}price_kurus'],
      ),
      navE4: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}nav_e4'],
      ),
      grossKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}gross_kurus'],
      )!,
      commissionKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}commission_kurus'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      stopOrderId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stop_order_id'],
      ),
      fundOrderId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fund_order_id'],
      ),
    );
  }

  @override
  Trades createAlias(String alias) {
    return Trades(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK ((instrument_kind = \'stock\') = (price_kurus IS NOT NULL AND nav_e4 IS NULL))',
    'CHECK ((instrument_kind = \'fund\') = (nav_e4 IS NOT NULL AND price_kurus IS NULL))',
    'CHECK (instrument_kind = \'fund\' OR gross_kurus = qty * price_kurus)',
    'CHECK ((instrument_kind = \'fund\') = (fund_order_id IS NOT NULL))',
    'CHECK ((source = \'stop_loss\') = (stop_order_id IS NOT NULL))',
    'CHECK (source = \'user\' OR (side = \'sell\' AND instrument_kind = \'stock\'))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class TradeRow extends DataClass implements Insertable<TradeRow> {
  final int id;
  final String clientOrderId;

  /// UUID v4 (user), 'stop:<id>' or 'fund:<id>'
  final int timeMs;

  /// market time of the priced tick / NAV day_ms
  final String instrumentKind;
  final String instrumentId;
  final String side;
  final int qty;

  /// shares or fund micro-units
  final int? priceKurus;
  final int? navE4;
  final int grossKurus;
  final int commissionKurus;
  final String source;
  final int? stopOrderId;
  final int? fundOrderId;
  const TradeRow({
    required this.id,
    required this.clientOrderId,
    required this.timeMs,
    required this.instrumentKind,
    required this.instrumentId,
    required this.side,
    required this.qty,
    this.priceKurus,
    this.navE4,
    required this.grossKurus,
    required this.commissionKurus,
    required this.source,
    this.stopOrderId,
    this.fundOrderId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['client_order_id'] = Variable<String>(clientOrderId);
    map['time_ms'] = Variable<int>(timeMs);
    map['instrument_kind'] = Variable<String>(instrumentKind);
    map['instrument_id'] = Variable<String>(instrumentId);
    map['side'] = Variable<String>(side);
    map['qty'] = Variable<int>(qty);
    if (!nullToAbsent || priceKurus != null) {
      map['price_kurus'] = Variable<int>(priceKurus);
    }
    if (!nullToAbsent || navE4 != null) {
      map['nav_e4'] = Variable<int>(navE4);
    }
    map['gross_kurus'] = Variable<int>(grossKurus);
    map['commission_kurus'] = Variable<int>(commissionKurus);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || stopOrderId != null) {
      map['stop_order_id'] = Variable<int>(stopOrderId);
    }
    if (!nullToAbsent || fundOrderId != null) {
      map['fund_order_id'] = Variable<int>(fundOrderId);
    }
    return map;
  }

  TradesCompanion toCompanion(bool nullToAbsent) {
    return TradesCompanion(
      id: Value(id),
      clientOrderId: Value(clientOrderId),
      timeMs: Value(timeMs),
      instrumentKind: Value(instrumentKind),
      instrumentId: Value(instrumentId),
      side: Value(side),
      qty: Value(qty),
      priceKurus: priceKurus == null && nullToAbsent
          ? const Value.absent()
          : Value(priceKurus),
      navE4: navE4 == null && nullToAbsent
          ? const Value.absent()
          : Value(navE4),
      grossKurus: Value(grossKurus),
      commissionKurus: Value(commissionKurus),
      source: Value(source),
      stopOrderId: stopOrderId == null && nullToAbsent
          ? const Value.absent()
          : Value(stopOrderId),
      fundOrderId: fundOrderId == null && nullToAbsent
          ? const Value.absent()
          : Value(fundOrderId),
    );
  }

  factory TradeRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TradeRow(
      id: serializer.fromJson<int>(json['id']),
      clientOrderId: serializer.fromJson<String>(json['client_order_id']),
      timeMs: serializer.fromJson<int>(json['time_ms']),
      instrumentKind: serializer.fromJson<String>(json['instrument_kind']),
      instrumentId: serializer.fromJson<String>(json['instrument_id']),
      side: serializer.fromJson<String>(json['side']),
      qty: serializer.fromJson<int>(json['qty']),
      priceKurus: serializer.fromJson<int?>(json['price_kurus']),
      navE4: serializer.fromJson<int?>(json['nav_e4']),
      grossKurus: serializer.fromJson<int>(json['gross_kurus']),
      commissionKurus: serializer.fromJson<int>(json['commission_kurus']),
      source: serializer.fromJson<String>(json['source']),
      stopOrderId: serializer.fromJson<int?>(json['stop_order_id']),
      fundOrderId: serializer.fromJson<int?>(json['fund_order_id']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'client_order_id': serializer.toJson<String>(clientOrderId),
      'time_ms': serializer.toJson<int>(timeMs),
      'instrument_kind': serializer.toJson<String>(instrumentKind),
      'instrument_id': serializer.toJson<String>(instrumentId),
      'side': serializer.toJson<String>(side),
      'qty': serializer.toJson<int>(qty),
      'price_kurus': serializer.toJson<int?>(priceKurus),
      'nav_e4': serializer.toJson<int?>(navE4),
      'gross_kurus': serializer.toJson<int>(grossKurus),
      'commission_kurus': serializer.toJson<int>(commissionKurus),
      'source': serializer.toJson<String>(source),
      'stop_order_id': serializer.toJson<int?>(stopOrderId),
      'fund_order_id': serializer.toJson<int?>(fundOrderId),
    };
  }

  TradeRow copyWith({
    int? id,
    String? clientOrderId,
    int? timeMs,
    String? instrumentKind,
    String? instrumentId,
    String? side,
    int? qty,
    Value<int?> priceKurus = const Value.absent(),
    Value<int?> navE4 = const Value.absent(),
    int? grossKurus,
    int? commissionKurus,
    String? source,
    Value<int?> stopOrderId = const Value.absent(),
    Value<int?> fundOrderId = const Value.absent(),
  }) => TradeRow(
    id: id ?? this.id,
    clientOrderId: clientOrderId ?? this.clientOrderId,
    timeMs: timeMs ?? this.timeMs,
    instrumentKind: instrumentKind ?? this.instrumentKind,
    instrumentId: instrumentId ?? this.instrumentId,
    side: side ?? this.side,
    qty: qty ?? this.qty,
    priceKurus: priceKurus.present ? priceKurus.value : this.priceKurus,
    navE4: navE4.present ? navE4.value : this.navE4,
    grossKurus: grossKurus ?? this.grossKurus,
    commissionKurus: commissionKurus ?? this.commissionKurus,
    source: source ?? this.source,
    stopOrderId: stopOrderId.present ? stopOrderId.value : this.stopOrderId,
    fundOrderId: fundOrderId.present ? fundOrderId.value : this.fundOrderId,
  );
  TradeRow copyWithCompanion(TradesCompanion data) {
    return TradeRow(
      id: data.id.present ? data.id.value : this.id,
      clientOrderId: data.clientOrderId.present
          ? data.clientOrderId.value
          : this.clientOrderId,
      timeMs: data.timeMs.present ? data.timeMs.value : this.timeMs,
      instrumentKind: data.instrumentKind.present
          ? data.instrumentKind.value
          : this.instrumentKind,
      instrumentId: data.instrumentId.present
          ? data.instrumentId.value
          : this.instrumentId,
      side: data.side.present ? data.side.value : this.side,
      qty: data.qty.present ? data.qty.value : this.qty,
      priceKurus: data.priceKurus.present
          ? data.priceKurus.value
          : this.priceKurus,
      navE4: data.navE4.present ? data.navE4.value : this.navE4,
      grossKurus: data.grossKurus.present
          ? data.grossKurus.value
          : this.grossKurus,
      commissionKurus: data.commissionKurus.present
          ? data.commissionKurus.value
          : this.commissionKurus,
      source: data.source.present ? data.source.value : this.source,
      stopOrderId: data.stopOrderId.present
          ? data.stopOrderId.value
          : this.stopOrderId,
      fundOrderId: data.fundOrderId.present
          ? data.fundOrderId.value
          : this.fundOrderId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TradeRow(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('timeMs: $timeMs, ')
          ..write('instrumentKind: $instrumentKind, ')
          ..write('instrumentId: $instrumentId, ')
          ..write('side: $side, ')
          ..write('qty: $qty, ')
          ..write('priceKurus: $priceKurus, ')
          ..write('navE4: $navE4, ')
          ..write('grossKurus: $grossKurus, ')
          ..write('commissionKurus: $commissionKurus, ')
          ..write('source: $source, ')
          ..write('stopOrderId: $stopOrderId, ')
          ..write('fundOrderId: $fundOrderId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    clientOrderId,
    timeMs,
    instrumentKind,
    instrumentId,
    side,
    qty,
    priceKurus,
    navE4,
    grossKurus,
    commissionKurus,
    source,
    stopOrderId,
    fundOrderId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TradeRow &&
          other.id == this.id &&
          other.clientOrderId == this.clientOrderId &&
          other.timeMs == this.timeMs &&
          other.instrumentKind == this.instrumentKind &&
          other.instrumentId == this.instrumentId &&
          other.side == this.side &&
          other.qty == this.qty &&
          other.priceKurus == this.priceKurus &&
          other.navE4 == this.navE4 &&
          other.grossKurus == this.grossKurus &&
          other.commissionKurus == this.commissionKurus &&
          other.source == this.source &&
          other.stopOrderId == this.stopOrderId &&
          other.fundOrderId == this.fundOrderId);
}

class TradesCompanion extends UpdateCompanion<TradeRow> {
  final Value<int> id;
  final Value<String> clientOrderId;
  final Value<int> timeMs;
  final Value<String> instrumentKind;
  final Value<String> instrumentId;
  final Value<String> side;
  final Value<int> qty;
  final Value<int?> priceKurus;
  final Value<int?> navE4;
  final Value<int> grossKurus;
  final Value<int> commissionKurus;
  final Value<String> source;
  final Value<int?> stopOrderId;
  final Value<int?> fundOrderId;
  const TradesCompanion({
    this.id = const Value.absent(),
    this.clientOrderId = const Value.absent(),
    this.timeMs = const Value.absent(),
    this.instrumentKind = const Value.absent(),
    this.instrumentId = const Value.absent(),
    this.side = const Value.absent(),
    this.qty = const Value.absent(),
    this.priceKurus = const Value.absent(),
    this.navE4 = const Value.absent(),
    this.grossKurus = const Value.absent(),
    this.commissionKurus = const Value.absent(),
    this.source = const Value.absent(),
    this.stopOrderId = const Value.absent(),
    this.fundOrderId = const Value.absent(),
  });
  TradesCompanion.insert({
    this.id = const Value.absent(),
    required String clientOrderId,
    required int timeMs,
    required String instrumentKind,
    required String instrumentId,
    required String side,
    required int qty,
    this.priceKurus = const Value.absent(),
    this.navE4 = const Value.absent(),
    required int grossKurus,
    required int commissionKurus,
    required String source,
    this.stopOrderId = const Value.absent(),
    this.fundOrderId = const Value.absent(),
  }) : clientOrderId = Value(clientOrderId),
       timeMs = Value(timeMs),
       instrumentKind = Value(instrumentKind),
       instrumentId = Value(instrumentId),
       side = Value(side),
       qty = Value(qty),
       grossKurus = Value(grossKurus),
       commissionKurus = Value(commissionKurus),
       source = Value(source);
  static Insertable<TradeRow> custom({
    Expression<int>? id,
    Expression<String>? clientOrderId,
    Expression<int>? timeMs,
    Expression<String>? instrumentKind,
    Expression<String>? instrumentId,
    Expression<String>? side,
    Expression<int>? qty,
    Expression<int>? priceKurus,
    Expression<int>? navE4,
    Expression<int>? grossKurus,
    Expression<int>? commissionKurus,
    Expression<String>? source,
    Expression<int>? stopOrderId,
    Expression<int>? fundOrderId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (clientOrderId != null) 'client_order_id': clientOrderId,
      if (timeMs != null) 'time_ms': timeMs,
      if (instrumentKind != null) 'instrument_kind': instrumentKind,
      if (instrumentId != null) 'instrument_id': instrumentId,
      if (side != null) 'side': side,
      if (qty != null) 'qty': qty,
      if (priceKurus != null) 'price_kurus': priceKurus,
      if (navE4 != null) 'nav_e4': navE4,
      if (grossKurus != null) 'gross_kurus': grossKurus,
      if (commissionKurus != null) 'commission_kurus': commissionKurus,
      if (source != null) 'source': source,
      if (stopOrderId != null) 'stop_order_id': stopOrderId,
      if (fundOrderId != null) 'fund_order_id': fundOrderId,
    });
  }

  TradesCompanion copyWith({
    Value<int>? id,
    Value<String>? clientOrderId,
    Value<int>? timeMs,
    Value<String>? instrumentKind,
    Value<String>? instrumentId,
    Value<String>? side,
    Value<int>? qty,
    Value<int?>? priceKurus,
    Value<int?>? navE4,
    Value<int>? grossKurus,
    Value<int>? commissionKurus,
    Value<String>? source,
    Value<int?>? stopOrderId,
    Value<int?>? fundOrderId,
  }) {
    return TradesCompanion(
      id: id ?? this.id,
      clientOrderId: clientOrderId ?? this.clientOrderId,
      timeMs: timeMs ?? this.timeMs,
      instrumentKind: instrumentKind ?? this.instrumentKind,
      instrumentId: instrumentId ?? this.instrumentId,
      side: side ?? this.side,
      qty: qty ?? this.qty,
      priceKurus: priceKurus ?? this.priceKurus,
      navE4: navE4 ?? this.navE4,
      grossKurus: grossKurus ?? this.grossKurus,
      commissionKurus: commissionKurus ?? this.commissionKurus,
      source: source ?? this.source,
      stopOrderId: stopOrderId ?? this.stopOrderId,
      fundOrderId: fundOrderId ?? this.fundOrderId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (clientOrderId.present) {
      map['client_order_id'] = Variable<String>(clientOrderId.value);
    }
    if (timeMs.present) {
      map['time_ms'] = Variable<int>(timeMs.value);
    }
    if (instrumentKind.present) {
      map['instrument_kind'] = Variable<String>(instrumentKind.value);
    }
    if (instrumentId.present) {
      map['instrument_id'] = Variable<String>(instrumentId.value);
    }
    if (side.present) {
      map['side'] = Variable<String>(side.value);
    }
    if (qty.present) {
      map['qty'] = Variable<int>(qty.value);
    }
    if (priceKurus.present) {
      map['price_kurus'] = Variable<int>(priceKurus.value);
    }
    if (navE4.present) {
      map['nav_e4'] = Variable<int>(navE4.value);
    }
    if (grossKurus.present) {
      map['gross_kurus'] = Variable<int>(grossKurus.value);
    }
    if (commissionKurus.present) {
      map['commission_kurus'] = Variable<int>(commissionKurus.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (stopOrderId.present) {
      map['stop_order_id'] = Variable<int>(stopOrderId.value);
    }
    if (fundOrderId.present) {
      map['fund_order_id'] = Variable<int>(fundOrderId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TradesCompanion(')
          ..write('id: $id, ')
          ..write('clientOrderId: $clientOrderId, ')
          ..write('timeMs: $timeMs, ')
          ..write('instrumentKind: $instrumentKind, ')
          ..write('instrumentId: $instrumentId, ')
          ..write('side: $side, ')
          ..write('qty: $qty, ')
          ..write('priceKurus: $priceKurus, ')
          ..write('navE4: $navE4, ')
          ..write('grossKurus: $grossKurus, ')
          ..write('commissionKurus: $commissionKurus, ')
          ..write('source: $source, ')
          ..write('stopOrderId: $stopOrderId, ')
          ..write('fundOrderId: $fundOrderId')
          ..write(')'))
        .toString();
  }
}

class DividendPayouts extends Table
    with TableInfo<DividendPayouts, DividendPayoutRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  DividendPayouts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _companyIdMeta = const VerificationMeta(
    'companyId',
  );
  late final GeneratedColumn<String> companyId = GeneratedColumn<String>(
    'company_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _exMsMeta = const VerificationMeta('exMs');
  late final GeneratedColumn<int> exMs = GeneratedColumn<int>(
    'ex_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (status IN (\'paid\', \'skipped\'))',
  );
  static const VerificationMeta _qtyHeldMeta = const VerificationMeta(
    'qtyHeld',
  );
  late final GeneratedColumn<int> qtyHeld = GeneratedColumn<int>(
    'qty_held',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (qty_held >= 0)',
  );
  static const VerificationMeta _amountPerShareKurusMeta =
      const VerificationMeta('amountPerShareKurus');
  late final GeneratedColumn<int> amountPerShareKurus = GeneratedColumn<int>(
    'amount_per_share_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (amount_per_share_kurus >= 0)',
  );
  static const VerificationMeta _amountKurusMeta = const VerificationMeta(
    'amountKurus',
  );
  late final GeneratedColumn<int> amountKurus = GeneratedColumn<int>(
    'amount_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (amount_kurus = qty_held * amount_per_share_kurus)',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    companyId,
    exMs,
    status,
    qtyHeld,
    amountPerShareKurus,
    amountKurus,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dividend_payouts';
  @override
  VerificationContext validateIntegrity(
    Insertable<DividendPayoutRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('company_id')) {
      context.handle(
        _companyIdMeta,
        companyId.isAcceptableOrUnknown(data['company_id']!, _companyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_companyIdMeta);
    }
    if (data.containsKey('ex_ms')) {
      context.handle(
        _exMsMeta,
        exMs.isAcceptableOrUnknown(data['ex_ms']!, _exMsMeta),
      );
    } else if (isInserting) {
      context.missing(_exMsMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('qty_held')) {
      context.handle(
        _qtyHeldMeta,
        qtyHeld.isAcceptableOrUnknown(data['qty_held']!, _qtyHeldMeta),
      );
    } else if (isInserting) {
      context.missing(_qtyHeldMeta);
    }
    if (data.containsKey('amount_per_share_kurus')) {
      context.handle(
        _amountPerShareKurusMeta,
        amountPerShareKurus.isAcceptableOrUnknown(
          data['amount_per_share_kurus']!,
          _amountPerShareKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountPerShareKurusMeta);
    }
    if (data.containsKey('amount_kurus')) {
      context.handle(
        _amountKurusMeta,
        amountKurus.isAcceptableOrUnknown(
          data['amount_kurus']!,
          _amountKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountKurusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {companyId, exMs},
  ];
  @override
  DividendPayoutRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DividendPayoutRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      companyId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}company_id'],
      )!,
      exMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ex_ms'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      qtyHeld: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}qty_held'],
      )!,
      amountPerShareKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_per_share_kurus'],
      )!,
      amountKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_kurus'],
      )!,
    );
  }

  @override
  DividendPayouts createAlias(String alias) {
    return DividendPayouts(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK ((status = \'paid\') = (amount_kurus > 0))',
    'UNIQUE (company_id, ex_ms)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class DividendPayoutRow extends DataClass
    implements Insertable<DividendPayoutRow> {
  final int id;
  final String companyId;
  final int exMs;
  final String status;
  final int qtyHeld;
  final int amountPerShareKurus;
  final int amountKurus;
  const DividendPayoutRow({
    required this.id,
    required this.companyId,
    required this.exMs,
    required this.status,
    required this.qtyHeld,
    required this.amountPerShareKurus,
    required this.amountKurus,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['company_id'] = Variable<String>(companyId);
    map['ex_ms'] = Variable<int>(exMs);
    map['status'] = Variable<String>(status);
    map['qty_held'] = Variable<int>(qtyHeld);
    map['amount_per_share_kurus'] = Variable<int>(amountPerShareKurus);
    map['amount_kurus'] = Variable<int>(amountKurus);
    return map;
  }

  DividendPayoutsCompanion toCompanion(bool nullToAbsent) {
    return DividendPayoutsCompanion(
      id: Value(id),
      companyId: Value(companyId),
      exMs: Value(exMs),
      status: Value(status),
      qtyHeld: Value(qtyHeld),
      amountPerShareKurus: Value(amountPerShareKurus),
      amountKurus: Value(amountKurus),
    );
  }

  factory DividendPayoutRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DividendPayoutRow(
      id: serializer.fromJson<int>(json['id']),
      companyId: serializer.fromJson<String>(json['company_id']),
      exMs: serializer.fromJson<int>(json['ex_ms']),
      status: serializer.fromJson<String>(json['status']),
      qtyHeld: serializer.fromJson<int>(json['qty_held']),
      amountPerShareKurus: serializer.fromJson<int>(
        json['amount_per_share_kurus'],
      ),
      amountKurus: serializer.fromJson<int>(json['amount_kurus']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'company_id': serializer.toJson<String>(companyId),
      'ex_ms': serializer.toJson<int>(exMs),
      'status': serializer.toJson<String>(status),
      'qty_held': serializer.toJson<int>(qtyHeld),
      'amount_per_share_kurus': serializer.toJson<int>(amountPerShareKurus),
      'amount_kurus': serializer.toJson<int>(amountKurus),
    };
  }

  DividendPayoutRow copyWith({
    int? id,
    String? companyId,
    int? exMs,
    String? status,
    int? qtyHeld,
    int? amountPerShareKurus,
    int? amountKurus,
  }) => DividendPayoutRow(
    id: id ?? this.id,
    companyId: companyId ?? this.companyId,
    exMs: exMs ?? this.exMs,
    status: status ?? this.status,
    qtyHeld: qtyHeld ?? this.qtyHeld,
    amountPerShareKurus: amountPerShareKurus ?? this.amountPerShareKurus,
    amountKurus: amountKurus ?? this.amountKurus,
  );
  DividendPayoutRow copyWithCompanion(DividendPayoutsCompanion data) {
    return DividendPayoutRow(
      id: data.id.present ? data.id.value : this.id,
      companyId: data.companyId.present ? data.companyId.value : this.companyId,
      exMs: data.exMs.present ? data.exMs.value : this.exMs,
      status: data.status.present ? data.status.value : this.status,
      qtyHeld: data.qtyHeld.present ? data.qtyHeld.value : this.qtyHeld,
      amountPerShareKurus: data.amountPerShareKurus.present
          ? data.amountPerShareKurus.value
          : this.amountPerShareKurus,
      amountKurus: data.amountKurus.present
          ? data.amountKurus.value
          : this.amountKurus,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DividendPayoutRow(')
          ..write('id: $id, ')
          ..write('companyId: $companyId, ')
          ..write('exMs: $exMs, ')
          ..write('status: $status, ')
          ..write('qtyHeld: $qtyHeld, ')
          ..write('amountPerShareKurus: $amountPerShareKurus, ')
          ..write('amountKurus: $amountKurus')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    companyId,
    exMs,
    status,
    qtyHeld,
    amountPerShareKurus,
    amountKurus,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DividendPayoutRow &&
          other.id == this.id &&
          other.companyId == this.companyId &&
          other.exMs == this.exMs &&
          other.status == this.status &&
          other.qtyHeld == this.qtyHeld &&
          other.amountPerShareKurus == this.amountPerShareKurus &&
          other.amountKurus == this.amountKurus);
}

class DividendPayoutsCompanion extends UpdateCompanion<DividendPayoutRow> {
  final Value<int> id;
  final Value<String> companyId;
  final Value<int> exMs;
  final Value<String> status;
  final Value<int> qtyHeld;
  final Value<int> amountPerShareKurus;
  final Value<int> amountKurus;
  const DividendPayoutsCompanion({
    this.id = const Value.absent(),
    this.companyId = const Value.absent(),
    this.exMs = const Value.absent(),
    this.status = const Value.absent(),
    this.qtyHeld = const Value.absent(),
    this.amountPerShareKurus = const Value.absent(),
    this.amountKurus = const Value.absent(),
  });
  DividendPayoutsCompanion.insert({
    this.id = const Value.absent(),
    required String companyId,
    required int exMs,
    required String status,
    required int qtyHeld,
    required int amountPerShareKurus,
    required int amountKurus,
  }) : companyId = Value(companyId),
       exMs = Value(exMs),
       status = Value(status),
       qtyHeld = Value(qtyHeld),
       amountPerShareKurus = Value(amountPerShareKurus),
       amountKurus = Value(amountKurus);
  static Insertable<DividendPayoutRow> custom({
    Expression<int>? id,
    Expression<String>? companyId,
    Expression<int>? exMs,
    Expression<String>? status,
    Expression<int>? qtyHeld,
    Expression<int>? amountPerShareKurus,
    Expression<int>? amountKurus,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (companyId != null) 'company_id': companyId,
      if (exMs != null) 'ex_ms': exMs,
      if (status != null) 'status': status,
      if (qtyHeld != null) 'qty_held': qtyHeld,
      if (amountPerShareKurus != null)
        'amount_per_share_kurus': amountPerShareKurus,
      if (amountKurus != null) 'amount_kurus': amountKurus,
    });
  }

  DividendPayoutsCompanion copyWith({
    Value<int>? id,
    Value<String>? companyId,
    Value<int>? exMs,
    Value<String>? status,
    Value<int>? qtyHeld,
    Value<int>? amountPerShareKurus,
    Value<int>? amountKurus,
  }) {
    return DividendPayoutsCompanion(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      exMs: exMs ?? this.exMs,
      status: status ?? this.status,
      qtyHeld: qtyHeld ?? this.qtyHeld,
      amountPerShareKurus: amountPerShareKurus ?? this.amountPerShareKurus,
      amountKurus: amountKurus ?? this.amountKurus,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (companyId.present) {
      map['company_id'] = Variable<String>(companyId.value);
    }
    if (exMs.present) {
      map['ex_ms'] = Variable<int>(exMs.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (qtyHeld.present) {
      map['qty_held'] = Variable<int>(qtyHeld.value);
    }
    if (amountPerShareKurus.present) {
      map['amount_per_share_kurus'] = Variable<int>(amountPerShareKurus.value);
    }
    if (amountKurus.present) {
      map['amount_kurus'] = Variable<int>(amountKurus.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DividendPayoutsCompanion(')
          ..write('id: $id, ')
          ..write('companyId: $companyId, ')
          ..write('exMs: $exMs, ')
          ..write('status: $status, ')
          ..write('qtyHeld: $qtyHeld, ')
          ..write('amountPerShareKurus: $amountPerShareKurus, ')
          ..write('amountKurus: $amountKurus')
          ..write(')'))
        .toString();
  }
}

class CashLedger extends Table with TableInfo<CashLedger, CashLedgerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  CashLedger(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _timeMsMeta = const VerificationMeta('timeMs');
  late final GeneratedColumn<int> timeMs = GeneratedColumn<int>(
    'time_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (kind IN (\'initial\', \'buy\', \'sell\', \'commission\', \'dividend\', \'reversal\'))',
  );
  static const VerificationMeta _amountKurusMeta = const VerificationMeta(
    'amountKurus',
  );
  late final GeneratedColumn<int> amountKurus = GeneratedColumn<int>(
    'amount_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (amount_kurus <> 0)',
  );
  static const VerificationMeta _balanceAfterKurusMeta = const VerificationMeta(
    'balanceAfterKurus',
  );
  late final GeneratedColumn<int> balanceAfterKurus = GeneratedColumn<int>(
    'balance_after_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (balance_after_kurus >= 0)',
  );
  static const VerificationMeta _tradeIdMeta = const VerificationMeta(
    'tradeId',
  );
  late final GeneratedColumn<int> tradeId = GeneratedColumn<int>(
    'trade_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES trades(id)',
  );
  static const VerificationMeta _dividendIdMeta = const VerificationMeta(
    'dividendId',
  );
  late final GeneratedColumn<int> dividendId = GeneratedColumn<int>(
    'dividend_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'UNIQUE REFERENCES dividend_payouts(id)',
  );
  static const VerificationMeta _reversesIdMeta = const VerificationMeta(
    'reversesId',
  );
  late final GeneratedColumn<int> reversesId = GeneratedColumn<int>(
    'reverses_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'UNIQUE REFERENCES cash_ledger(id)',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    timeMs,
    kind,
    amountKurus,
    balanceAfterKurus,
    tradeId,
    dividendId,
    reversesId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cash_ledger';
  @override
  VerificationContext validateIntegrity(
    Insertable<CashLedgerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('time_ms')) {
      context.handle(
        _timeMsMeta,
        timeMs.isAcceptableOrUnknown(data['time_ms']!, _timeMsMeta),
      );
    } else if (isInserting) {
      context.missing(_timeMsMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('amount_kurus')) {
      context.handle(
        _amountKurusMeta,
        amountKurus.isAcceptableOrUnknown(
          data['amount_kurus']!,
          _amountKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountKurusMeta);
    }
    if (data.containsKey('balance_after_kurus')) {
      context.handle(
        _balanceAfterKurusMeta,
        balanceAfterKurus.isAcceptableOrUnknown(
          data['balance_after_kurus']!,
          _balanceAfterKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_balanceAfterKurusMeta);
    }
    if (data.containsKey('trade_id')) {
      context.handle(
        _tradeIdMeta,
        tradeId.isAcceptableOrUnknown(data['trade_id']!, _tradeIdMeta),
      );
    }
    if (data.containsKey('dividend_id')) {
      context.handle(
        _dividendIdMeta,
        dividendId.isAcceptableOrUnknown(data['dividend_id']!, _dividendIdMeta),
      );
    }
    if (data.containsKey('reverses_id')) {
      context.handle(
        _reversesIdMeta,
        reversesId.isAcceptableOrUnknown(data['reverses_id']!, _reversesIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CashLedgerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CashLedgerRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      timeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}time_ms'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      amountKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_kurus'],
      )!,
      balanceAfterKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}balance_after_kurus'],
      )!,
      tradeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trade_id'],
      ),
      dividendId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dividend_id'],
      ),
      reversesId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reverses_id'],
      ),
    );
  }

  @override
  CashLedger createAlias(String alias) {
    return CashLedger(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK ((kind IN (\'buy\', \'sell\', \'commission\')) = (trade_id IS NOT NULL))',
    'CHECK ((kind = \'dividend\') = (dividend_id IS NOT NULL))',
    'CHECK ((kind = \'reversal\') = (reverses_id IS NOT NULL))',
    'CHECK (kind <> \'initial\' OR amount_kurus > 0)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class CashLedgerRow extends DataClass implements Insertable<CashLedgerRow> {
  final int id;
  final int timeMs;
  final String kind;
  final int amountKurus;
  final int balanceAfterKurus;

  /// cash never negative
  final int? tradeId;
  final int? dividendId;
  final int? reversesId;
  const CashLedgerRow({
    required this.id,
    required this.timeMs,
    required this.kind,
    required this.amountKurus,
    required this.balanceAfterKurus,
    this.tradeId,
    this.dividendId,
    this.reversesId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['time_ms'] = Variable<int>(timeMs);
    map['kind'] = Variable<String>(kind);
    map['amount_kurus'] = Variable<int>(amountKurus);
    map['balance_after_kurus'] = Variable<int>(balanceAfterKurus);
    if (!nullToAbsent || tradeId != null) {
      map['trade_id'] = Variable<int>(tradeId);
    }
    if (!nullToAbsent || dividendId != null) {
      map['dividend_id'] = Variable<int>(dividendId);
    }
    if (!nullToAbsent || reversesId != null) {
      map['reverses_id'] = Variable<int>(reversesId);
    }
    return map;
  }

  CashLedgerCompanion toCompanion(bool nullToAbsent) {
    return CashLedgerCompanion(
      id: Value(id),
      timeMs: Value(timeMs),
      kind: Value(kind),
      amountKurus: Value(amountKurus),
      balanceAfterKurus: Value(balanceAfterKurus),
      tradeId: tradeId == null && nullToAbsent
          ? const Value.absent()
          : Value(tradeId),
      dividendId: dividendId == null && nullToAbsent
          ? const Value.absent()
          : Value(dividendId),
      reversesId: reversesId == null && nullToAbsent
          ? const Value.absent()
          : Value(reversesId),
    );
  }

  factory CashLedgerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CashLedgerRow(
      id: serializer.fromJson<int>(json['id']),
      timeMs: serializer.fromJson<int>(json['time_ms']),
      kind: serializer.fromJson<String>(json['kind']),
      amountKurus: serializer.fromJson<int>(json['amount_kurus']),
      balanceAfterKurus: serializer.fromJson<int>(json['balance_after_kurus']),
      tradeId: serializer.fromJson<int?>(json['trade_id']),
      dividendId: serializer.fromJson<int?>(json['dividend_id']),
      reversesId: serializer.fromJson<int?>(json['reverses_id']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'time_ms': serializer.toJson<int>(timeMs),
      'kind': serializer.toJson<String>(kind),
      'amount_kurus': serializer.toJson<int>(amountKurus),
      'balance_after_kurus': serializer.toJson<int>(balanceAfterKurus),
      'trade_id': serializer.toJson<int?>(tradeId),
      'dividend_id': serializer.toJson<int?>(dividendId),
      'reverses_id': serializer.toJson<int?>(reversesId),
    };
  }

  CashLedgerRow copyWith({
    int? id,
    int? timeMs,
    String? kind,
    int? amountKurus,
    int? balanceAfterKurus,
    Value<int?> tradeId = const Value.absent(),
    Value<int?> dividendId = const Value.absent(),
    Value<int?> reversesId = const Value.absent(),
  }) => CashLedgerRow(
    id: id ?? this.id,
    timeMs: timeMs ?? this.timeMs,
    kind: kind ?? this.kind,
    amountKurus: amountKurus ?? this.amountKurus,
    balanceAfterKurus: balanceAfterKurus ?? this.balanceAfterKurus,
    tradeId: tradeId.present ? tradeId.value : this.tradeId,
    dividendId: dividendId.present ? dividendId.value : this.dividendId,
    reversesId: reversesId.present ? reversesId.value : this.reversesId,
  );
  CashLedgerRow copyWithCompanion(CashLedgerCompanion data) {
    return CashLedgerRow(
      id: data.id.present ? data.id.value : this.id,
      timeMs: data.timeMs.present ? data.timeMs.value : this.timeMs,
      kind: data.kind.present ? data.kind.value : this.kind,
      amountKurus: data.amountKurus.present
          ? data.amountKurus.value
          : this.amountKurus,
      balanceAfterKurus: data.balanceAfterKurus.present
          ? data.balanceAfterKurus.value
          : this.balanceAfterKurus,
      tradeId: data.tradeId.present ? data.tradeId.value : this.tradeId,
      dividendId: data.dividendId.present
          ? data.dividendId.value
          : this.dividendId,
      reversesId: data.reversesId.present
          ? data.reversesId.value
          : this.reversesId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CashLedgerRow(')
          ..write('id: $id, ')
          ..write('timeMs: $timeMs, ')
          ..write('kind: $kind, ')
          ..write('amountKurus: $amountKurus, ')
          ..write('balanceAfterKurus: $balanceAfterKurus, ')
          ..write('tradeId: $tradeId, ')
          ..write('dividendId: $dividendId, ')
          ..write('reversesId: $reversesId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    timeMs,
    kind,
    amountKurus,
    balanceAfterKurus,
    tradeId,
    dividendId,
    reversesId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CashLedgerRow &&
          other.id == this.id &&
          other.timeMs == this.timeMs &&
          other.kind == this.kind &&
          other.amountKurus == this.amountKurus &&
          other.balanceAfterKurus == this.balanceAfterKurus &&
          other.tradeId == this.tradeId &&
          other.dividendId == this.dividendId &&
          other.reversesId == this.reversesId);
}

class CashLedgerCompanion extends UpdateCompanion<CashLedgerRow> {
  final Value<int> id;
  final Value<int> timeMs;
  final Value<String> kind;
  final Value<int> amountKurus;
  final Value<int> balanceAfterKurus;
  final Value<int?> tradeId;
  final Value<int?> dividendId;
  final Value<int?> reversesId;
  const CashLedgerCompanion({
    this.id = const Value.absent(),
    this.timeMs = const Value.absent(),
    this.kind = const Value.absent(),
    this.amountKurus = const Value.absent(),
    this.balanceAfterKurus = const Value.absent(),
    this.tradeId = const Value.absent(),
    this.dividendId = const Value.absent(),
    this.reversesId = const Value.absent(),
  });
  CashLedgerCompanion.insert({
    this.id = const Value.absent(),
    required int timeMs,
    required String kind,
    required int amountKurus,
    required int balanceAfterKurus,
    this.tradeId = const Value.absent(),
    this.dividendId = const Value.absent(),
    this.reversesId = const Value.absent(),
  }) : timeMs = Value(timeMs),
       kind = Value(kind),
       amountKurus = Value(amountKurus),
       balanceAfterKurus = Value(balanceAfterKurus);
  static Insertable<CashLedgerRow> custom({
    Expression<int>? id,
    Expression<int>? timeMs,
    Expression<String>? kind,
    Expression<int>? amountKurus,
    Expression<int>? balanceAfterKurus,
    Expression<int>? tradeId,
    Expression<int>? dividendId,
    Expression<int>? reversesId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (timeMs != null) 'time_ms': timeMs,
      if (kind != null) 'kind': kind,
      if (amountKurus != null) 'amount_kurus': amountKurus,
      if (balanceAfterKurus != null) 'balance_after_kurus': balanceAfterKurus,
      if (tradeId != null) 'trade_id': tradeId,
      if (dividendId != null) 'dividend_id': dividendId,
      if (reversesId != null) 'reverses_id': reversesId,
    });
  }

  CashLedgerCompanion copyWith({
    Value<int>? id,
    Value<int>? timeMs,
    Value<String>? kind,
    Value<int>? amountKurus,
    Value<int>? balanceAfterKurus,
    Value<int?>? tradeId,
    Value<int?>? dividendId,
    Value<int?>? reversesId,
  }) {
    return CashLedgerCompanion(
      id: id ?? this.id,
      timeMs: timeMs ?? this.timeMs,
      kind: kind ?? this.kind,
      amountKurus: amountKurus ?? this.amountKurus,
      balanceAfterKurus: balanceAfterKurus ?? this.balanceAfterKurus,
      tradeId: tradeId ?? this.tradeId,
      dividendId: dividendId ?? this.dividendId,
      reversesId: reversesId ?? this.reversesId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (timeMs.present) {
      map['time_ms'] = Variable<int>(timeMs.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (amountKurus.present) {
      map['amount_kurus'] = Variable<int>(amountKurus.value);
    }
    if (balanceAfterKurus.present) {
      map['balance_after_kurus'] = Variable<int>(balanceAfterKurus.value);
    }
    if (tradeId.present) {
      map['trade_id'] = Variable<int>(tradeId.value);
    }
    if (dividendId.present) {
      map['dividend_id'] = Variable<int>(dividendId.value);
    }
    if (reversesId.present) {
      map['reverses_id'] = Variable<int>(reversesId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CashLedgerCompanion(')
          ..write('id: $id, ')
          ..write('timeMs: $timeMs, ')
          ..write('kind: $kind, ')
          ..write('amountKurus: $amountKurus, ')
          ..write('balanceAfterKurus: $balanceAfterKurus, ')
          ..write('tradeId: $tradeId, ')
          ..write('dividendId: $dividendId, ')
          ..write('reversesId: $reversesId')
          ..write(')'))
        .toString();
  }
}

class Positions extends Table with TableInfo<Positions, PositionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Positions(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instrumentIdMeta = const VerificationMeta(
    'instrumentId',
  );
  late final GeneratedColumn<String> instrumentId = GeneratedColumn<String>(
    'instrument_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY',
  );
  static const VerificationMeta _instrumentKindMeta = const VerificationMeta(
    'instrumentKind',
  );
  late final GeneratedColumn<String> instrumentKind = GeneratedColumn<String>(
    'instrument_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (instrument_kind IN (\'stock\', \'fund\'))',
  );
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  late final GeneratedColumn<int> qty = GeneratedColumn<int>(
    'qty',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (qty >= 0)',
  );
  static const VerificationMeta _costBasisKurusMeta = const VerificationMeta(
    'costBasisKurus',
  );
  late final GeneratedColumn<int> costBasisKurus = GeneratedColumn<int>(
    'cost_basis_kurus',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (cost_basis_kurus >= 0)',
  );
  @override
  List<GeneratedColumn> get $columns => [
    instrumentId,
    instrumentKind,
    qty,
    costBasisKurus,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'positions';
  @override
  VerificationContext validateIntegrity(
    Insertable<PositionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instrument_id')) {
      context.handle(
        _instrumentIdMeta,
        instrumentId.isAcceptableOrUnknown(
          data['instrument_id']!,
          _instrumentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_instrumentIdMeta);
    }
    if (data.containsKey('instrument_kind')) {
      context.handle(
        _instrumentKindMeta,
        instrumentKind.isAcceptableOrUnknown(
          data['instrument_kind']!,
          _instrumentKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_instrumentKindMeta);
    }
    if (data.containsKey('qty')) {
      context.handle(
        _qtyMeta,
        qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta),
      );
    } else if (isInserting) {
      context.missing(_qtyMeta);
    }
    if (data.containsKey('cost_basis_kurus')) {
      context.handle(
        _costBasisKurusMeta,
        costBasisKurus.isAcceptableOrUnknown(
          data['cost_basis_kurus']!,
          _costBasisKurusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_costBasisKurusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instrumentId};
  @override
  PositionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PositionRow(
      instrumentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument_id'],
      )!,
      instrumentKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instrument_kind'],
      )!,
      qty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}qty'],
      )!,
      costBasisKurus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_basis_kurus'],
      )!,
    );
  }

  @override
  Positions createAlias(String alias) {
    return Positions(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK (qty > 0 OR cost_basis_kurus = 0)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class PositionRow extends DataClass implements Insertable<PositionRow> {
  final String instrumentId;

  /// company and fund ids are unique across universe
  final String instrumentKind;
  final int qty;

  /// oversell guard (2nd layer)
  final int costBasisKurus;
  const PositionRow({
    required this.instrumentId,
    required this.instrumentKind,
    required this.qty,
    required this.costBasisKurus,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instrument_id'] = Variable<String>(instrumentId);
    map['instrument_kind'] = Variable<String>(instrumentKind);
    map['qty'] = Variable<int>(qty);
    map['cost_basis_kurus'] = Variable<int>(costBasisKurus);
    return map;
  }

  PositionsCompanion toCompanion(bool nullToAbsent) {
    return PositionsCompanion(
      instrumentId: Value(instrumentId),
      instrumentKind: Value(instrumentKind),
      qty: Value(qty),
      costBasisKurus: Value(costBasisKurus),
    );
  }

  factory PositionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PositionRow(
      instrumentId: serializer.fromJson<String>(json['instrument_id']),
      instrumentKind: serializer.fromJson<String>(json['instrument_kind']),
      qty: serializer.fromJson<int>(json['qty']),
      costBasisKurus: serializer.fromJson<int>(json['cost_basis_kurus']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instrument_id': serializer.toJson<String>(instrumentId),
      'instrument_kind': serializer.toJson<String>(instrumentKind),
      'qty': serializer.toJson<int>(qty),
      'cost_basis_kurus': serializer.toJson<int>(costBasisKurus),
    };
  }

  PositionRow copyWith({
    String? instrumentId,
    String? instrumentKind,
    int? qty,
    int? costBasisKurus,
  }) => PositionRow(
    instrumentId: instrumentId ?? this.instrumentId,
    instrumentKind: instrumentKind ?? this.instrumentKind,
    qty: qty ?? this.qty,
    costBasisKurus: costBasisKurus ?? this.costBasisKurus,
  );
  PositionRow copyWithCompanion(PositionsCompanion data) {
    return PositionRow(
      instrumentId: data.instrumentId.present
          ? data.instrumentId.value
          : this.instrumentId,
      instrumentKind: data.instrumentKind.present
          ? data.instrumentKind.value
          : this.instrumentKind,
      qty: data.qty.present ? data.qty.value : this.qty,
      costBasisKurus: data.costBasisKurus.present
          ? data.costBasisKurus.value
          : this.costBasisKurus,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PositionRow(')
          ..write('instrumentId: $instrumentId, ')
          ..write('instrumentKind: $instrumentKind, ')
          ..write('qty: $qty, ')
          ..write('costBasisKurus: $costBasisKurus')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(instrumentId, instrumentKind, qty, costBasisKurus);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PositionRow &&
          other.instrumentId == this.instrumentId &&
          other.instrumentKind == this.instrumentKind &&
          other.qty == this.qty &&
          other.costBasisKurus == this.costBasisKurus);
}

class PositionsCompanion extends UpdateCompanion<PositionRow> {
  final Value<String> instrumentId;
  final Value<String> instrumentKind;
  final Value<int> qty;
  final Value<int> costBasisKurus;
  final Value<int> rowid;
  const PositionsCompanion({
    this.instrumentId = const Value.absent(),
    this.instrumentKind = const Value.absent(),
    this.qty = const Value.absent(),
    this.costBasisKurus = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PositionsCompanion.insert({
    required String instrumentId,
    required String instrumentKind,
    required int qty,
    required int costBasisKurus,
    this.rowid = const Value.absent(),
  }) : instrumentId = Value(instrumentId),
       instrumentKind = Value(instrumentKind),
       qty = Value(qty),
       costBasisKurus = Value(costBasisKurus);
  static Insertable<PositionRow> custom({
    Expression<String>? instrumentId,
    Expression<String>? instrumentKind,
    Expression<int>? qty,
    Expression<int>? costBasisKurus,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instrumentId != null) 'instrument_id': instrumentId,
      if (instrumentKind != null) 'instrument_kind': instrumentKind,
      if (qty != null) 'qty': qty,
      if (costBasisKurus != null) 'cost_basis_kurus': costBasisKurus,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PositionsCompanion copyWith({
    Value<String>? instrumentId,
    Value<String>? instrumentKind,
    Value<int>? qty,
    Value<int>? costBasisKurus,
    Value<int>? rowid,
  }) {
    return PositionsCompanion(
      instrumentId: instrumentId ?? this.instrumentId,
      instrumentKind: instrumentKind ?? this.instrumentKind,
      qty: qty ?? this.qty,
      costBasisKurus: costBasisKurus ?? this.costBasisKurus,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instrumentId.present) {
      map['instrument_id'] = Variable<String>(instrumentId.value);
    }
    if (instrumentKind.present) {
      map['instrument_kind'] = Variable<String>(instrumentKind.value);
    }
    if (qty.present) {
      map['qty'] = Variable<int>(qty.value);
    }
    if (costBasisKurus.present) {
      map['cost_basis_kurus'] = Variable<int>(costBasisKurus.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PositionsCompanion(')
          ..write('instrumentId: $instrumentId, ')
          ..write('instrumentKind: $instrumentKind, ')
          ..write('qty: $qty, ')
          ..write('costBasisKurus: $costBasisKurus, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Progress extends Table with TableInfo<Progress, ProgressRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Progress(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (id = 1)',
  );
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  late final GeneratedColumn<int> level = GeneratedColumn<int>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (level >= 1)',
  );
  @override
  List<GeneratedColumn> get $columns => [id, level];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProgressRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('level')) {
      context.handle(
        _levelMeta,
        level.isAcceptableOrUnknown(data['level']!, _levelMeta),
      );
    } else if (isInserting) {
      context.missing(_levelMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ProgressRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProgressRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      level: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}level'],
      )!,
    );
  }

  @override
  Progress createAlias(String alias) {
    return Progress(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class ProgressRow extends DataClass implements Insertable<ProgressRow> {
  final int id;
  final int level;
  const ProgressRow({required this.id, required this.level});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['level'] = Variable<int>(level);
    return map;
  }

  ProgressCompanion toCompanion(bool nullToAbsent) {
    return ProgressCompanion(id: Value(id), level: Value(level));
  }

  factory ProgressRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProgressRow(
      id: serializer.fromJson<int>(json['id']),
      level: serializer.fromJson<int>(json['level']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'level': serializer.toJson<int>(level),
    };
  }

  ProgressRow copyWith({int? id, int? level}) =>
      ProgressRow(id: id ?? this.id, level: level ?? this.level);
  ProgressRow copyWithCompanion(ProgressCompanion data) {
    return ProgressRow(
      id: data.id.present ? data.id.value : this.id,
      level: data.level.present ? data.level.value : this.level,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProgressRow(')
          ..write('id: $id, ')
          ..write('level: $level')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, level);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProgressRow &&
          other.id == this.id &&
          other.level == this.level);
}

class ProgressCompanion extends UpdateCompanion<ProgressRow> {
  final Value<int> id;
  final Value<int> level;
  const ProgressCompanion({
    this.id = const Value.absent(),
    this.level = const Value.absent(),
  });
  ProgressCompanion.insert({this.id = const Value.absent(), required int level})
    : level = Value(level);
  static Insertable<ProgressRow> custom({
    Expression<int>? id,
    Expression<int>? level,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (level != null) 'level': level,
    });
  }

  ProgressCompanion copyWith({Value<int>? id, Value<int>? level}) {
    return ProgressCompanion(id: id ?? this.id, level: level ?? this.level);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (level.present) {
      map['level'] = Variable<int>(level.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProgressCompanion(')
          ..write('id: $id, ')
          ..write('level: $level')
          ..write(')'))
        .toString();
  }
}

class LessonProgress extends Table
    with TableInfo<LessonProgress, LessonProgressRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  LessonProgress(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lessonIdMeta = const VerificationMeta(
    'lessonId',
  );
  late final GeneratedColumn<String> lessonId = GeneratedColumn<String>(
    'lesson_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY',
  );
  static const VerificationMeta _completedMsMeta = const VerificationMeta(
    'completedMs',
  );
  late final GeneratedColumn<int> completedMs = GeneratedColumn<int>(
    'completed_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [lessonId, completedMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lesson_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<LessonProgressRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('lesson_id')) {
      context.handle(
        _lessonIdMeta,
        lessonId.isAcceptableOrUnknown(data['lesson_id']!, _lessonIdMeta),
      );
    } else if (isInserting) {
      context.missing(_lessonIdMeta);
    }
    if (data.containsKey('completed_ms')) {
      context.handle(
        _completedMsMeta,
        completedMs.isAcceptableOrUnknown(
          data['completed_ms']!,
          _completedMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_completedMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {lessonId};
  @override
  LessonProgressRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LessonProgressRow(
      lessonId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lesson_id'],
      )!,
      completedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_ms'],
      )!,
    );
  }

  @override
  LessonProgress createAlias(String alias) {
    return LessonProgress(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class LessonProgressRow extends DataClass
    implements Insertable<LessonProgressRow> {
  final String lessonId;
  final int completedMs;
  const LessonProgressRow({required this.lessonId, required this.completedMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['lesson_id'] = Variable<String>(lessonId);
    map['completed_ms'] = Variable<int>(completedMs);
    return map;
  }

  LessonProgressCompanion toCompanion(bool nullToAbsent) {
    return LessonProgressCompanion(
      lessonId: Value(lessonId),
      completedMs: Value(completedMs),
    );
  }

  factory LessonProgressRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LessonProgressRow(
      lessonId: serializer.fromJson<String>(json['lesson_id']),
      completedMs: serializer.fromJson<int>(json['completed_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'lesson_id': serializer.toJson<String>(lessonId),
      'completed_ms': serializer.toJson<int>(completedMs),
    };
  }

  LessonProgressRow copyWith({String? lessonId, int? completedMs}) =>
      LessonProgressRow(
        lessonId: lessonId ?? this.lessonId,
        completedMs: completedMs ?? this.completedMs,
      );
  LessonProgressRow copyWithCompanion(LessonProgressCompanion data) {
    return LessonProgressRow(
      lessonId: data.lessonId.present ? data.lessonId.value : this.lessonId,
      completedMs: data.completedMs.present
          ? data.completedMs.value
          : this.completedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LessonProgressRow(')
          ..write('lessonId: $lessonId, ')
          ..write('completedMs: $completedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(lessonId, completedMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LessonProgressRow &&
          other.lessonId == this.lessonId &&
          other.completedMs == this.completedMs);
}

class LessonProgressCompanion extends UpdateCompanion<LessonProgressRow> {
  final Value<String> lessonId;
  final Value<int> completedMs;
  final Value<int> rowid;
  const LessonProgressCompanion({
    this.lessonId = const Value.absent(),
    this.completedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LessonProgressCompanion.insert({
    required String lessonId,
    required int completedMs,
    this.rowid = const Value.absent(),
  }) : lessonId = Value(lessonId),
       completedMs = Value(completedMs);
  static Insertable<LessonProgressRow> custom({
    Expression<String>? lessonId,
    Expression<int>? completedMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (lessonId != null) 'lesson_id': lessonId,
      if (completedMs != null) 'completed_ms': completedMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LessonProgressCompanion copyWith({
    Value<String>? lessonId,
    Value<int>? completedMs,
    Value<int>? rowid,
  }) {
    return LessonProgressCompanion(
      lessonId: lessonId ?? this.lessonId,
      completedMs: completedMs ?? this.completedMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (lessonId.present) {
      map['lesson_id'] = Variable<String>(lessonId.value);
    }
    if (completedMs.present) {
      map['completed_ms'] = Variable<int>(completedMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LessonProgressCompanion(')
          ..write('lessonId: $lessonId, ')
          ..write('completedMs: $completedMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class LevelEvents extends Table with TableInfo<LevelEvents, LevelEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  LevelEvents(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  late final GeneratedColumn<int> level = GeneratedColumn<int>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'PRIMARY KEY CHECK (level >= 2)',
  );
  static const VerificationMeta _attainedMsMeta = const VerificationMeta(
    'attainedMs',
  );
  late final GeneratedColumn<int> attainedMs = GeneratedColumn<int>(
    'attained_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [level, attainedMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'level_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<LevelEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('level')) {
      context.handle(
        _levelMeta,
        level.isAcceptableOrUnknown(data['level']!, _levelMeta),
      );
    }
    if (data.containsKey('attained_ms')) {
      context.handle(
        _attainedMsMeta,
        attainedMs.isAcceptableOrUnknown(data['attained_ms']!, _attainedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_attainedMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {level};
  @override
  LevelEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LevelEventRow(
      level: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}level'],
      )!,
      attainedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attained_ms'],
      )!,
    );
  }

  @override
  LevelEvents createAlias(String alias) {
    return LevelEvents(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class LevelEventRow extends DataClass implements Insertable<LevelEventRow> {
  /// one row per title earned
  final int level;
  final int attainedMs;
  const LevelEventRow({required this.level, required this.attainedMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['level'] = Variable<int>(level);
    map['attained_ms'] = Variable<int>(attainedMs);
    return map;
  }

  LevelEventsCompanion toCompanion(bool nullToAbsent) {
    return LevelEventsCompanion(
      level: Value(level),
      attainedMs: Value(attainedMs),
    );
  }

  factory LevelEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LevelEventRow(
      level: serializer.fromJson<int>(json['level']),
      attainedMs: serializer.fromJson<int>(json['attained_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'level': serializer.toJson<int>(level),
      'attained_ms': serializer.toJson<int>(attainedMs),
    };
  }

  LevelEventRow copyWith({int? level, int? attainedMs}) => LevelEventRow(
    level: level ?? this.level,
    attainedMs: attainedMs ?? this.attainedMs,
  );
  LevelEventRow copyWithCompanion(LevelEventsCompanion data) {
    return LevelEventRow(
      level: data.level.present ? data.level.value : this.level,
      attainedMs: data.attainedMs.present
          ? data.attainedMs.value
          : this.attainedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LevelEventRow(')
          ..write('level: $level, ')
          ..write('attainedMs: $attainedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(level, attainedMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LevelEventRow &&
          other.level == this.level &&
          other.attainedMs == this.attainedMs);
}

class LevelEventsCompanion extends UpdateCompanion<LevelEventRow> {
  final Value<int> level;
  final Value<int> attainedMs;
  const LevelEventsCompanion({
    this.level = const Value.absent(),
    this.attainedMs = const Value.absent(),
  });
  LevelEventsCompanion.insert({
    this.level = const Value.absent(),
    required int attainedMs,
  }) : attainedMs = Value(attainedMs);
  static Insertable<LevelEventRow> custom({
    Expression<int>? level,
    Expression<int>? attainedMs,
  }) {
    return RawValuesInsertable({
      if (level != null) 'level': level,
      if (attainedMs != null) 'attained_ms': attainedMs,
    });
  }

  LevelEventsCompanion copyWith({Value<int>? level, Value<int>? attainedMs}) {
    return LevelEventsCompanion(
      level: level ?? this.level,
      attainedMs: attainedMs ?? this.attainedMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (level.present) {
      map['level'] = Variable<int>(level.value);
    }
    if (attainedMs.present) {
      map['attained_ms'] = Variable<int>(attainedMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LevelEventsCompanion(')
          ..write('level: $level, ')
          ..write('attainedMs: $attainedMs')
          ..write(')'))
        .toString();
  }
}

class LessonPopups extends Table with TableInfo<LessonPopups, LessonPopupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  LessonPopups(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lessonIdMeta = const VerificationMeta(
    'lessonId',
  );
  late final GeneratedColumn<String> lessonId = GeneratedColumn<String>(
    'lesson_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY',
  );
  static const VerificationMeta _seenMsMeta = const VerificationMeta('seenMs');
  late final GeneratedColumn<int> seenMs = GeneratedColumn<int>(
    'seen_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [lessonId, seenMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lesson_popups';
  @override
  VerificationContext validateIntegrity(
    Insertable<LessonPopupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('lesson_id')) {
      context.handle(
        _lessonIdMeta,
        lessonId.isAcceptableOrUnknown(data['lesson_id']!, _lessonIdMeta),
      );
    } else if (isInserting) {
      context.missing(_lessonIdMeta);
    }
    if (data.containsKey('seen_ms')) {
      context.handle(
        _seenMsMeta,
        seenMs.isAcceptableOrUnknown(data['seen_ms']!, _seenMsMeta),
      );
    } else if (isInserting) {
      context.missing(_seenMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {lessonId};
  @override
  LessonPopupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LessonPopupRow(
      lessonId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lesson_id'],
      )!,
      seenMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seen_ms'],
      )!,
    );
  }

  @override
  LessonPopups createAlias(String alias) {
    return LessonPopups(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class LessonPopupRow extends DataClass implements Insertable<LessonPopupRow> {
  /// shown once, opened or skipped
  final String lessonId;
  final int seenMs;
  const LessonPopupRow({required this.lessonId, required this.seenMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['lesson_id'] = Variable<String>(lessonId);
    map['seen_ms'] = Variable<int>(seenMs);
    return map;
  }

  LessonPopupsCompanion toCompanion(bool nullToAbsent) {
    return LessonPopupsCompanion(
      lessonId: Value(lessonId),
      seenMs: Value(seenMs),
    );
  }

  factory LessonPopupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LessonPopupRow(
      lessonId: serializer.fromJson<String>(json['lesson_id']),
      seenMs: serializer.fromJson<int>(json['seen_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'lesson_id': serializer.toJson<String>(lessonId),
      'seen_ms': serializer.toJson<int>(seenMs),
    };
  }

  LessonPopupRow copyWith({String? lessonId, int? seenMs}) => LessonPopupRow(
    lessonId: lessonId ?? this.lessonId,
    seenMs: seenMs ?? this.seenMs,
  );
  LessonPopupRow copyWithCompanion(LessonPopupsCompanion data) {
    return LessonPopupRow(
      lessonId: data.lessonId.present ? data.lessonId.value : this.lessonId,
      seenMs: data.seenMs.present ? data.seenMs.value : this.seenMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LessonPopupRow(')
          ..write('lessonId: $lessonId, ')
          ..write('seenMs: $seenMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(lessonId, seenMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LessonPopupRow &&
          other.lessonId == this.lessonId &&
          other.seenMs == this.seenMs);
}

class LessonPopupsCompanion extends UpdateCompanion<LessonPopupRow> {
  final Value<String> lessonId;
  final Value<int> seenMs;
  final Value<int> rowid;
  const LessonPopupsCompanion({
    this.lessonId = const Value.absent(),
    this.seenMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LessonPopupsCompanion.insert({
    required String lessonId,
    required int seenMs,
    this.rowid = const Value.absent(),
  }) : lessonId = Value(lessonId),
       seenMs = Value(seenMs);
  static Insertable<LessonPopupRow> custom({
    Expression<String>? lessonId,
    Expression<int>? seenMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (lessonId != null) 'lesson_id': lessonId,
      if (seenMs != null) 'seen_ms': seenMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LessonPopupsCompanion copyWith({
    Value<String>? lessonId,
    Value<int>? seenMs,
    Value<int>? rowid,
  }) {
    return LessonPopupsCompanion(
      lessonId: lessonId ?? this.lessonId,
      seenMs: seenMs ?? this.seenMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (lessonId.present) {
      map['lesson_id'] = Variable<String>(lessonId.value);
    }
    if (seenMs.present) {
      map['seen_ms'] = Variable<int>(seenMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LessonPopupsCompanion(')
          ..write('lessonId: $lessonId, ')
          ..write('seenMs: $seenMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Settings extends Table with TableInfo<Settings, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Settings(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'PRIMARY KEY',
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  Settings createAlias(String alias) {
    return Settings(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  /// device-local preferences, never synced
  final String key;
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SettingRow copyWith({String? key, String? value}) =>
      SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(SettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$LedgerDatabase extends GeneratedDatabase {
  _$LedgerDatabase(QueryExecutor e) : super(e);
  late final Meta meta = Meta(this);
  late final MarketCursor marketCursor = MarketCursor(this);
  late final StopOrders stopOrders = StopOrders(this);
  late final Index oneActiveStop = Index(
    'one_active_stop',
    'CREATE UNIQUE INDEX one_active_stop ON stop_orders (instrument_id) WHERE status = \'active\'',
  );
  late final FundOrders fundOrders = FundOrders(this);
  late final Trades trades = Trades(this);
  late final DividendPayouts dividendPayouts = DividendPayouts(this);
  late final CashLedger cashLedger = CashLedger(this);
  late final Index oneInitial = Index(
    'one_initial',
    'CREATE UNIQUE INDEX one_initial ON cash_ledger (kind) WHERE kind = \'initial\'',
  );
  late final Index oneRowPerTradeKind = Index(
    'one_row_per_trade_kind',
    'CREATE UNIQUE INDEX one_row_per_trade_kind ON cash_ledger (trade_id, kind) WHERE trade_id IS NOT NULL',
  );
  late final Positions positions = Positions(this);
  late final Progress progress = Progress(this);
  late final LessonProgress lessonProgress = LessonProgress(this);
  late final LevelEvents levelEvents = LevelEvents(this);
  late final LessonPopups lessonPopups = LessonPopups(this);
  late final Settings settings = Settings(this);
  late final Trigger cashLedgerNoUpdate = Trigger(
    'CREATE TRIGGER cash_ledger_no_update BEFORE UPDATE ON cash_ledger BEGIN SELECT RAISE (ABORT, \'ledger_append_only\'); END',
    'cash_ledger_no_update',
  );
  late final Trigger cashLedgerNoDelete = Trigger(
    'CREATE TRIGGER cash_ledger_no_delete BEFORE DELETE ON cash_ledger BEGIN SELECT RAISE (ABORT, \'ledger_append_only\'); END',
    'cash_ledger_no_delete',
  );
  late final Trigger tradesNoUpdate = Trigger(
    'CREATE TRIGGER trades_no_update BEFORE UPDATE ON trades BEGIN SELECT RAISE (ABORT, \'trades_append_only\'); END',
    'trades_no_update',
  );
  late final Trigger tradesNoDelete = Trigger(
    'CREATE TRIGGER trades_no_delete BEFORE DELETE ON trades BEGIN SELECT RAISE (ABORT, \'trades_append_only\'); END',
    'trades_no_delete',
  );
  late final Trigger dividendPayoutsNoUpdate = Trigger(
    'CREATE TRIGGER dividend_payouts_no_update BEFORE UPDATE ON dividend_payouts BEGIN SELECT RAISE (ABORT, \'payouts_append_only\'); END',
    'dividend_payouts_no_update',
  );
  late final Trigger dividendPayoutsNoDelete = Trigger(
    'CREATE TRIGGER dividend_payouts_no_delete BEFORE DELETE ON dividend_payouts BEGIN SELECT RAISE (ABORT, \'payouts_append_only\'); END',
    'dividend_payouts_no_delete',
  );
  late final Trigger levelEventsNoUpdate = Trigger(
    'CREATE TRIGGER level_events_no_update BEFORE UPDATE ON level_events BEGIN SELECT RAISE (ABORT, \'levels_append_only\'); END',
    'level_events_no_update',
  );
  late final Trigger levelEventsNoDelete = Trigger(
    'CREATE TRIGGER level_events_no_delete BEFORE DELETE ON level_events BEGIN SELECT RAISE (ABORT, \'levels_append_only\'); END',
    'level_events_no_delete',
  );
  late final Trigger lessonProgressNoUpdate = Trigger(
    'CREATE TRIGGER lesson_progress_no_update BEFORE UPDATE ON lesson_progress BEGIN SELECT RAISE (ABORT, \'lessons_append_only\'); END',
    'lesson_progress_no_update',
  );
  late final Trigger lessonProgressNoDelete = Trigger(
    'CREATE TRIGGER lesson_progress_no_delete BEFORE DELETE ON lesson_progress BEGIN SELECT RAISE (ABORT, \'lessons_append_only\'); END',
    'lesson_progress_no_delete',
  );
  late final Trigger lessonPopupsNoUpdate = Trigger(
    'CREATE TRIGGER lesson_popups_no_update BEFORE UPDATE ON lesson_popups BEGIN SELECT RAISE (ABORT, \'popups_append_only\'); END',
    'lesson_popups_no_update',
  );
  late final Trigger lessonPopupsNoDelete = Trigger(
    'CREATE TRIGGER lesson_popups_no_delete BEFORE DELETE ON lesson_popups BEGIN SELECT RAISE (ABORT, \'popups_append_only\'); END',
    'lesson_popups_no_delete',
  );
  late final Trigger cashLedgerBalance = Trigger(
    'CREATE TRIGGER cash_ledger_balance BEFORE INSERT ON cash_ledger WHEN NEW.balance_after_kurus IS NOT COALESCE((SELECT balance_after_kurus FROM cash_ledger ORDER BY id DESC LIMIT 1), 0) + NEW.amount_kurus BEGIN SELECT RAISE (ABORT, \'ledger_balance_mismatch\'); END',
    'cash_ledger_balance',
  );
  late final Trigger cashLedgerMonotonic = Trigger(
    'CREATE TRIGGER cash_ledger_monotonic BEFORE INSERT ON cash_ledger WHEN NEW.time_ms < COALESCE((SELECT time_ms FROM cash_ledger ORDER BY id DESC LIMIT 1), NEW.time_ms) BEGIN SELECT RAISE (ABORT, \'ledger_time_backwards\'); END',
    'cash_ledger_monotonic',
  );
  late final Trigger marketCursorMonotonic = Trigger(
    'CREATE TRIGGER market_cursor_monotonic BEFORE UPDATE ON market_cursor WHEN NEW.applied_ms < OLD.applied_ms BEGIN SELECT RAISE (ABORT, \'cursor_backwards\'); END',
    'market_cursor_monotonic',
  );
  late final Trigger marketCursorNoDelete = Trigger(
    'CREATE TRIGGER market_cursor_no_delete BEFORE DELETE ON market_cursor BEGIN SELECT RAISE (ABORT, \'cursor_no_delete\'); END',
    'market_cursor_no_delete',
  );
  late final Trigger tradesMatchFundOrder = Trigger(
    'CREATE TRIGGER trades_match_fund_order BEFORE INSERT ON trades WHEN NEW.fund_order_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM fund_orders AS o WHERE o.id = NEW.fund_order_id AND o.status = \'pending\' AND o.fund_id = NEW.instrument_id AND o.side = NEW.side AND ((o.side = \'buy\' AND NEW.gross_kurus = o.amount_kurus) OR (o.side = \'sell\' AND NEW.qty = o.qty)) AND NEW.time_ms > o.created_ms AND NEW.client_order_id = \'fund:\' || o.id) BEGIN SELECT RAISE (ABORT, \'trade_order_mismatch\'); END',
    'trades_match_fund_order',
  );
  late final Trigger tradesMatchStopOrder = Trigger(
    'CREATE TRIGGER trades_match_stop_order BEFORE INSERT ON trades WHEN NEW.stop_order_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM stop_orders AS s WHERE s.id = NEW.stop_order_id AND s.status = \'active\' AND s.instrument_id = NEW.instrument_id AND NEW.side = \'sell\' AND NEW.qty <= s.qty AND NEW.price_kurus <= s.trigger_price_kurus AND NEW.time_ms > s.created_ms AND NEW.client_order_id = \'stop:\' || s.id) BEGIN SELECT RAISE (ABORT, \'trade_order_mismatch\'); END',
    'trades_match_stop_order',
  );
  late final Trigger cashLedgerMatchesTrade = Trigger(
    'CREATE TRIGGER cash_ledger_matches_trade BEFORE INSERT ON cash_ledger WHEN NEW.trade_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM trades AS t WHERE t.id = NEW.trade_id AND t.time_ms = NEW.time_ms AND NEW.amount_kurus = CASE WHEN NEW.kind = \'buy\' AND t.side = \'buy\' THEN -t.gross_kurus WHEN NEW.kind = \'sell\' AND t.side = \'sell\' THEN t.gross_kurus WHEN NEW.kind = \'commission\' THEN -t.commission_kurus END) BEGIN SELECT RAISE (ABORT, \'ledger_trade_mismatch\'); END',
    'cash_ledger_matches_trade',
  );
  late final Trigger cashLedgerMatchesDividend = Trigger(
    'CREATE TRIGGER cash_ledger_matches_dividend BEFORE INSERT ON cash_ledger WHEN NEW.dividend_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dividend_payouts AS p WHERE p.id = NEW.dividend_id AND p.status = \'paid\' AND p.ex_ms = NEW.time_ms AND p.amount_kurus = NEW.amount_kurus) BEGIN SELECT RAISE (ABORT, \'ledger_dividend_mismatch\'); END',
    'cash_ledger_matches_dividend',
  );
  late final Trigger cashLedgerReversal = Trigger(
    'CREATE TRIGGER cash_ledger_reversal BEFORE INSERT ON cash_ledger WHEN NEW.kind = \'reversal\' AND NOT EXISTS (SELECT 1 FROM cash_ledger AS r WHERE r.id = NEW.reverses_id AND r.kind = \'dividend\' AND NEW.amount_kurus = -r.amount_kurus) BEGIN SELECT RAISE (ABORT, \'reversal_mismatch\'); END',
    'cash_ledger_reversal',
  );
  late final Trigger stopOrdersTransition = Trigger(
    'CREATE TRIGGER stop_orders_transition BEFORE UPDATE ON stop_orders WHEN OLD.status <> \'active\' OR NEW.status = \'active\' OR NEW.id IS NOT OLD.id OR NEW.client_order_id IS NOT OLD.client_order_id OR NEW.instrument_id IS NOT OLD.instrument_id OR NEW.qty IS NOT OLD.qty OR NEW.trigger_price_kurus IS NOT OLD.trigger_price_kurus OR NEW.created_ms IS NOT OLD.created_ms BEGIN SELECT RAISE (ABORT, \'stop_order_transition\'); END',
    'stop_orders_transition',
  );
  late final Trigger stopOrdersNoDelete = Trigger(
    'CREATE TRIGGER stop_orders_no_delete BEFORE DELETE ON stop_orders BEGIN SELECT RAISE (ABORT, \'stop_orders_no_delete\'); END',
    'stop_orders_no_delete',
  );
  late final Trigger fundOrdersTransition = Trigger(
    'CREATE TRIGGER fund_orders_transition BEFORE UPDATE ON fund_orders WHEN OLD.status <> \'pending\' OR NEW.status = \'pending\' OR NEW.id IS NOT OLD.id OR NEW.client_order_id IS NOT OLD.client_order_id OR NEW.fund_id IS NOT OLD.fund_id OR NEW.side IS NOT OLD.side OR NEW.amount_kurus IS NOT OLD.amount_kurus OR NEW.qty IS NOT OLD.qty OR NEW.created_ms IS NOT OLD.created_ms BEGIN SELECT RAISE (ABORT, \'fund_order_transition\'); END',
    'fund_orders_transition',
  );
  late final Trigger fundOrdersNoDelete = Trigger(
    'CREATE TRIGGER fund_orders_no_delete BEFORE DELETE ON fund_orders BEGIN SELECT RAISE (ABORT, \'fund_orders_no_delete\'); END',
    'fund_orders_no_delete',
  );
  late final Trigger levelEventsInOrder = Trigger(
    'CREATE TRIGGER level_events_in_order BEFORE INSERT ON level_events WHEN NEW.level IS NOT (SELECT level + 1 FROM progress WHERE id = 1) BEGIN SELECT RAISE (ABORT, \'level_order\'); END',
    'level_events_in_order',
  );
  late final Trigger progressTransition = Trigger(
    'CREATE TRIGGER progress_transition BEFORE UPDATE ON progress WHEN NEW.id IS NOT OLD.id OR NEW.level IS NOT OLD.level + 1 OR NOT EXISTS (SELECT 1 FROM level_events AS e WHERE e.level = NEW.level) BEGIN SELECT RAISE (ABORT, \'level_transition\'); END',
    'progress_transition',
  );
  late final Trigger progressNoDelete = Trigger(
    'CREATE TRIGGER progress_no_delete BEFORE DELETE ON progress BEGIN SELECT RAISE (ABORT, \'progress_no_delete\'); END',
    'progress_no_delete',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    meta,
    marketCursor,
    stopOrders,
    oneActiveStop,
    fundOrders,
    trades,
    dividendPayouts,
    cashLedger,
    oneInitial,
    oneRowPerTradeKind,
    positions,
    progress,
    lessonProgress,
    levelEvents,
    lessonPopups,
    settings,
    cashLedgerNoUpdate,
    cashLedgerNoDelete,
    tradesNoUpdate,
    tradesNoDelete,
    dividendPayoutsNoUpdate,
    dividendPayoutsNoDelete,
    levelEventsNoUpdate,
    levelEventsNoDelete,
    lessonProgressNoUpdate,
    lessonProgressNoDelete,
    lessonPopupsNoUpdate,
    lessonPopupsNoDelete,
    cashLedgerBalance,
    cashLedgerMonotonic,
    marketCursorMonotonic,
    marketCursorNoDelete,
    tradesMatchFundOrder,
    tradesMatchStopOrder,
    cashLedgerMatchesTrade,
    cashLedgerMatchesDividend,
    cashLedgerReversal,
    stopOrdersTransition,
    stopOrdersNoDelete,
    fundOrdersTransition,
    fundOrdersNoDelete,
    levelEventsInOrder,
    progressTransition,
    progressNoDelete,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'trades',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'trades',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'dividend_payouts',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'dividend_payouts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'level_events',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'level_events',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'lesson_progress',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'lesson_progress',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'lesson_popups',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'lesson_popups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'market_cursor',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'market_cursor',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'trades',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'trades',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cash_ledger',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stop_orders',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stop_orders',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'fund_orders',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'fund_orders',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'level_events',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'progress',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'progress',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [],
    ),
  ]);
}
