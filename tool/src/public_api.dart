/// Everything that users of a package can see, without the code behind it.
class PublicApi {
  const PublicApi({
    required this.package,
    required this.libraries,
    required this.elements,
    required this.isValid,
  });

  final String package;

  /// The names that every public library exports, such as `rate_kit.dart`.
  final Map<String, Set<String>> libraries;

  /// The exported elements that a package of this repository declares.
  final Map<String, ApiElement> elements;

  /// Whether all types could be read.
  final bool isValid;

  bool exports(String name) {
    return libraries.values.any((names) => names.contains(name));
  }
}

/// An exported type, extension, typedef, function, or variable.
class ApiElement {
  const ApiElement({
    required this.package,
    required this.definition,
    this.abilities = const <String>{},
    this.supertypes = const <String>{},
    this.cases = const <String>{},
    this.isBaseType = false,
    this.members = const <String, ApiMember>{},
  });

  static const String extended = 'extended';
  static const String implemented = 'implemented';
  static const String mixedIn = 'mixed in';
  static const String exhaustive = 'used in a switch without a default case';

  /// The package that declares it.
  final String package;

  /// Its first line, such as `class Mutation<T>`.
  final String definition;

  /// What users can do with it: "it can be ...".
  final Set<String> abilities;

  final Set<String> supertypes;

  /// The values of an enum, or the direct subtypes of a sealed class.
  final Set<String> cases;

  /// Whether it is a mixin or an abstract class, which users extend.
  final bool isBaseType;

  /// The members by their label, such as `.run()`, including inherited ones.
  ///
  /// A function or a variable has itself as its only member.
  final Map<String, ApiMember> members;

  /// Whether classes of users can be subtypes of it.
  bool get isOpen {
    return abilities.contains(extended) ||
        abilities.contains(implemented) ||
        abilities.contains(mixedIn);
  }
}

/// A constructor, method, getter, setter, or function.
class ApiMember {
  const ApiMember({
    required this.type,
    required this.typeParameters,
    required this.parameters,
    required this.abilities,
    required this.isAbstract,
    required this.isHook,
    required this.inheritedFrom,
  });

  static const String constant = 'const';
  static const String created = 'called to create an object';
  static const String superCalled = 'called by a subclass';
  static const String calledOnClass = 'called on the class';
  static const String calledOnObject = 'called on an object';

  /// The type that it returns, or an empty text for a constructor.
  final String type;

  final String typeParameters;

  /// Named parameters by their name, and the others by their position.
  final Map<String, ApiParameter> parameters;

  /// What users can do with it: "it can be ...".
  final Set<String> abilities;

  final bool isAbstract;

  /// Whether an annotation says that subclasses call or override it.
  final bool isHook;

  /// The type that declares it, when users can see that type too.
  final String? inheritedFrom;
}

class ApiParameter {
  const ApiParameter({
    required this.name,
    required this.type,
    required this.isRequired,
    required this.defaultValue,
  });

  final String name;
  final String type;
  final bool isRequired;
  final String? defaultValue;
}
