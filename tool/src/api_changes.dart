import 'public_api.dart';

/// Describes every change from [older] to [newer] that can break code which
/// uses the package.
List<String> breakingChanges(PublicApi older, PublicApi newer) {
  return <String>[
    ..._removedNames(older, newer),
    for (final MapEntry<String, ApiElement> entry in older.elements.entries)
      if (!_isReportedByOwner(entry.value, newer.elements[entry.key], older))
        ..._elementChanges(entry.key, older, newer),
  ];
}

Iterable<String> _removedNames(PublicApi older, PublicApi newer) sync* {
  for (final MapEntry<String, Set<String>> library in older.libraries.entries) {
    final Set<String>? names = newer.libraries[library.key];
    if (names == null) {
      yield '${library.key} was removed.';
      continue;
    }
    for (final String name in library.value.difference(names)) {
      yield '$name was removed from ${library.key}.';
    }
  }
}

/// Whether [older] only exports an element that another package declares.
bool _isReportedByOwner(
  ApiElement element,
  ApiElement? newElement,
  PublicApi older,
) {
  return element.package != older.package &&
      element.package == newElement?.package;
}

Iterable<String> _elementChanges(
  String name,
  PublicApi olderApi,
  PublicApi newerApi,
) sync* {
  final ApiElement older = olderApi.elements[name]!;
  final ApiElement? newer = newerApi.elements[name];
  if (newer == null) {
    if (newerApi.exports(name)) yield '$name now comes from another package.';
    return;
  }

  if (older.definition != newer.definition) {
    yield '$name changed: ${older.definition} → ${newer.definition}.';
  }
  for (final String ability in older.abilities.difference(newer.abilities)) {
    yield '$name can no longer be $ability.';
  }
  for (final String type in older.supertypes.difference(newer.supertypes)) {
    yield '$name is no longer a $type.';
  }
  yield* _newCases(name, older, newer);
  for (final MapEntry<String, ApiMember> entry in older.members.entries) {
    final ApiMember? member = newer.members[entry.key];
    // The type that declares a member reports its changes.
    if (entry.value.inheritedFrom != null) continue;
    if (member == null) {
      yield '$name${entry.key} was removed.';
    } else {
      yield* _memberChanges(
        '$name${entry.key}',
        entry.value,
        member,
        isOverridden: _isOverridden(entry.value, older),
      );
    }
  }
  yield* _newDuties(name, older, newer, olderApi);
}

/// Users only list all cases in a switch when they can name every one.
Iterable<String> _newCases(
  String name,
  ApiElement older,
  ApiElement newer,
) sync* {
  if (!newer.abilities.contains(ApiElement.exhaustive)) return;
  if (older.cases.any((name) => name.startsWith('_'))) return;
  for (final String value in newer.cases.difference(older.cases)) {
    yield '$name has a new case that switches must handle: $value.';
  }
}

/// The members that existing subtypes have to add.
Iterable<String> _newDuties(
  String name,
  ApiElement older,
  ApiElement newer,
  PublicApi olderApi,
) sync* {
  if (!older.isOpen || !newer.isOpen) return;
  for (final MapEntry<String, ApiMember> entry in newer.members.entries) {
    final ApiMember member = entry.value;
    if (!member.isAbstract) continue;
    if (older.members[entry.key]?.isAbstract ?? false) continue;

    final ApiElement? owner = olderApi.elements[member.inheritedFrom];
    final bool isReportedByOwner =
        owner != null && !(owner.members[entry.key]?.isAbstract ?? false);
    if (!isReportedByOwner) {
      yield '$name${entry.key} must now be added by every subtype.';
    }
  }
}

/// Whether classes of users are expected to override [member] of [type].
bool _isOverridden(ApiMember member, ApiElement type) {
  if (!member.abilities.contains(ApiMember.calledOnObject)) return false;
  if (member.isAbstract) return type.isOpen;
  return type.isBaseType || type.isOpen && member.isHook;
}

Iterable<String> _memberChanges(
  String label,
  ApiMember older,
  ApiMember newer, {
  required bool isOverridden,
}) sync* {
  for (final String ability in older.abilities.difference(newer.abilities)) {
    yield '$label can no longer be $ability.';
  }
  if (older.typeParameters != newer.typeParameters) {
    yield '$label has other type parameters: '
        '${_orNone(older.typeParameters)} → ${_orNone(newer.typeParameters)}.';
  }
  if (!_isSame(older.type, newer.type, orNullable: !isOverridden)) {
    yield '$label has another type: ${older.type} → ${newer.type}.';
  }
  for (final MapEntry<String, ApiParameter> entry in older.parameters.entries) {
    final ApiParameter? parameter = newer.parameters[entry.key];
    if (parameter == null) {
      yield '$label no longer has the parameter ${entry.value.name}.';
    } else {
      yield* _parameterChanges(
        label,
        entry.value,
        parameter,
        isOverridden: isOverridden,
      );
    }
  }
  for (final MapEntry<String, ApiParameter> entry in newer.parameters.entries) {
    if (older.parameters.containsKey(entry.key)) continue;
    if (entry.value.isRequired) {
      yield '$label now requires ${entry.value.name}.';
    } else if (isOverridden) {
      yield '$label has the new parameter ${entry.value.name}, which '
          'overriding methods must add.';
    }
  }
}

Iterable<String> _parameterChanges(
  String label,
  ApiParameter older,
  ApiParameter newer, {
  required bool isOverridden,
}) sync* {
  if (!_isSame(newer.type, older.type, orNullable: !isOverridden)) {
    yield '$label has another type for ${older.name}: '
        '${older.type} → ${newer.type}.';
  }
  if (newer.isRequired && !older.isRequired) {
    yield '$label now requires ${newer.name}.';
  } else if (older.isRequired && !newer.isRequired) {
    if (isOverridden) {
      yield '$label has the optional parameter ${newer.name}, which '
          'overriding methods must make optional too.';
    }
  } else if (older.defaultValue != newer.defaultValue) {
    yield '$label has another default for ${newer.name}: '
        '${older.defaultValue} → ${newer.defaultValue}.';
  }
}

/// Whether [type] is [other], or accepts it and null.
bool _isSame(String type, String other, {required bool orNullable}) {
  return type == other || orNullable && type == '$other?';
}

String _orNone(String typeParameters) {
  return typeParameters.isEmpty ? 'none' : typeParameters;
}
