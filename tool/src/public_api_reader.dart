import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

import 'failure.dart';
import 'public_api.dart';

/// Reads the public API of packages in the repository at [root].
class PublicApiReader {
  PublicApiReader(this.root, {required this.packages})
    : _contexts = AnalysisContextCollection(
        includedPaths: <String>[
          for (final String package in packages)
            if (_libraryFolder(root, package).existsSync())
              _libraryFolder(root, package).path,
        ],
      );

  final Directory root;

  /// All packages of the repository.
  final Set<String> packages;

  final AnalysisContextCollection _contexts;

  Future<PublicApi> read(String package) async {
    final Directory folder = _libraryFolder(root, package);
    final List<String> libraries = <String>[
      if (folder.existsSync())
        for (final File file
            in folder.listSync(recursive: true).whereType<File>())
          if (file.path.endsWith('.dart')) _relativePath(file, folder),
    ]..sort();

    final Map<String, LibraryElement> elements = <String, LibraryElement>{
      for (final String library in libraries)
        if (!library.startsWith('src/'))
          library: await _readLibrary(package, library),
    };
    if (elements.isEmpty) throw Failure('$package has no public library.');
    return _ElementReader(package, packages).read(elements);
  }

  Future<LibraryElement> _readLibrary(String package, String library) async {
    final String folder = _libraryFolder(root, package).path;
    final SomeLibraryElementResult result = await _contexts
        .contextFor('$folder${Platform.pathSeparator}$library')
        .currentSession
        .getLibraryByUri('package:$package/$library');
    if (result is LibraryElementResult) return result.element;
    throw Failure(
      'package:$package/$library cannot be read. Run "flutter pub get" first.',
    );
  }

  static Directory _libraryFolder(Directory root, String package) {
    final String path = Directory.fromUri(
      root.absolute.uri.resolve('packages/$package/lib'),
    ).path;
    return Directory(path);
  }

  static String _relativePath(File file, Directory folder) {
    return file.path.substring(folder.path.length + 1).replaceAll(r'\', '/');
  }
}

/// Turns the exported elements of one package into its [PublicApi].
class _ElementReader {
  _ElementReader(this._package, this._packages);

  final String _package;
  final Set<String> _packages;

  final Set<String> _exportedNames = <String>{};
  bool _isValid = true;

  PublicApi read(Map<String, LibraryElement> libraries) {
    final Map<String, Map<String, Element>> exports =
        <String, Map<String, Element>>{
          for (final MapEntry<String, LibraryElement> library
              in libraries.entries)
            library.key: <String, Element>{
              for (final MapEntry<String, Element> export
                  in library.value.exportNamespace.definedNames2.entries)
                if (!_isHidden(export.value)) export.key: export.value,
            },
        };
    for (final Map<String, Element> names in exports.values) {
      _exportedNames.addAll(names.keys);
    }
    final Map<String, ApiElement> elements = <String, ApiElement>{
      for (final Map<String, Element> names in exports.values)
        for (final MapEntry<String, Element> export in names.entries)
          if (_packages.contains(_packageOf(export.value)))
            export.key: _readElement(export.value),
    };
    return PublicApi(
      package: _package,
      libraries: <String, Set<String>>{
        for (final String library in exports.keys)
          library: <String>{
            ...exports[library]!.keys,
            ..._missingExports(libraries[library]!),
          },
      },
      elements: elements,
      isValid: _isValid,
    );
  }

  /// The libraries that [library] exports, but that no longer exist.
  Set<String> _missingExports(LibraryElement library) {
    final Set<String> missing = <String>{};
    final Set<LibraryElement> visited = <LibraryElement>{};
    void visit(LibraryElement library) {
      if (_packageOf(library) != _package || !visited.add(library)) return;
      for (final LibraryFragment fragment in library.fragments) {
        for (final LibraryExport export in fragment.libraryExports) {
          final LibraryElement? exported = export.exportedLibrary;
          final DirectiveUri uri = export.uri;
          if (exported != null) {
            visit(exported);
          } else if (uri is DirectiveUriWithRelativeUriString) {
            missing.add('Everything in ${uri.relativeUriString}');
          }
        }
      }
    }

    visit(library);
    return missing;
  }

  ApiElement _readElement(Element element) {
    return switch (element) {
      InterfaceElement() => _readType(element),
      ExtensionElement() => ApiElement(
        package: _packageOf(element)!,
        definition:
            'extension ${element.name}'
            '${_typeParameters(element.typeParameters)} '
            'on ${_type(element.extendedType)}',
        members: _declaredMembers(element),
      ),
      TypeAliasElement() => ApiElement(
        package: _packageOf(element)!,
        definition:
            'typedef ${element.name}'
            '${_typeParameters(element.typeParameters)} '
            '= ${_type(element.aliasedType)}',
      ),
      ExecutableElement() => ApiElement(
        package: _packageOf(element)!,
        definition: switch (element) {
          GetterElement() => 'getter ${element.displayName}',
          SetterElement() => 'setter ${element.displayName}',
          _ => 'function ${element.displayName}',
        },
        members: <String, ApiMember>{'': _readMember(element)},
      ),
      _ => throw Failure('Unknown kind of element: ${element.displayName}.'),
    };
  }

  ApiElement _readType(InterfaceElement element) {
    final Set<String> abilities = <String>{
      if (_canExtend(element)) ApiElement.extended,
      if (_canImplement(element)) ApiElement.implemented,
      if (_canMixIn(element)) ApiElement.mixedIn,
      if (_cases(element) != null) ApiElement.exhaustive,
    };
    return ApiElement(
      package: _packageOf(element)!,
      definition: _definition(element),
      abilities: abilities,
      supertypes: <String>{
        for (final InterfaceType type in element.allSupertypes)
          if (!type.isDartCoreObject && _isVisible(type.element)) _type(type),
      },
      cases: _cases(element) ?? const <String>{},
      isBaseType:
          abilities.contains(ApiElement.mixedIn) ||
          abilities.contains(ApiElement.extended) &&
              element is ClassElement &&
              element.isAbstract,
      members: <String, ApiMember>{
        for (final ConstructorElement constructor in element.constructors)
          if (!_isHidden(constructor) && _canCall(constructor))
            constructor.name == 'new' ? '()' : '.${constructor.name}()':
                _readMember(constructor),
        ..._inheritedMembers(element),
        ..._declaredMembers(element),
      },
    );
  }

  String _definition(InterfaceElement element) {
    final String name =
        '${element.name}${_typeParameters(element.typeParameters)}';
    return switch (element) {
      EnumElement() => 'enum $name',
      MixinElement() => 'mixin $name',
      ExtensionTypeElement() =>
        'extension type $name(${_type(element.representation.type)})',
      _ => 'class $name',
    };
  }

  bool _canExtend(InterfaceElement element) {
    return element is ClassElement &&
        element.isExtendableOutside &&
        element.constructors.any(
          (constructor) => constructor.isGenerative && !_isHidden(constructor),
        );
  }

  bool _canImplement(InterfaceElement element) {
    return switch (element) {
      ClassElement() => element.isImplementableOutside,
      MixinElement() => element.isImplementableOutside,
      _ => false,
    };
  }

  bool _canMixIn(InterfaceElement element) {
    return element is MixinElement ||
        element is ClassElement && element.isMixableOutside;
  }

  /// Whether users can create an object or a subclass with [constructor].
  bool _canCall(ConstructorElement constructor) {
    return constructor.isFactory ||
        _canExtend(constructor.enclosingElement) ||
        _canCreate(constructor);
  }

  bool _canCreate(ConstructorElement constructor) {
    final InterfaceElement type = constructor.enclosingElement;
    return constructor.isFactory ||
        type is ExtensionTypeElement ||
        type is ClassElement && type.isConstructable;
  }

  /// The cases that a switch over [element] has to handle.
  Set<String>? _cases(InterfaceElement element) {
    if (element is EnumElement) {
      return <String>{
        for (final FieldElement value in element.constants) value.displayName,
      };
    }
    if (element is! ClassElement || !element.isSealed) return null;
    return <String>{
      for (final InterfaceElement type
          in element.directSubtypesOfSealed ?? const <InterfaceElement>[])
        type.displayName,
    };
  }

  Map<String, ApiMember> _declaredMembers(InstanceElement element) {
    return <String, ApiMember>{
      for (final ExecutableElement member in <ExecutableElement>[
        ...element.getters,
        ...element.setters,
        ...element.methods,
      ])
        if (!_isHidden(member)) _label(member): _readMember(member),
    };
  }

  Map<String, ApiMember> _inheritedMembers(InterfaceElement element) {
    final Map<String, ApiMember> members = <String, ApiMember>{};
    for (final ExecutableElement member in element.inheritedMembers.values) {
      if (_isHidden(member)) continue;
      final Element? owner = member.baseElement.enclosingElement;
      members[_label(member)] = _readMember(
        member,
        inheritedFrom: owner != null && _isVisible(owner)
            ? owner.displayName
            : null,
      );
    }
    return members;
  }

  ApiMember _readMember(ExecutableElement element, {String? inheritedFrom}) {
    final Metadata metadata = element.metadata;
    return ApiMember(
      type: element is ConstructorElement ? '' : _type(element.returnType),
      typeParameters: _typeParameters(element.typeParameters),
      parameters: _parameters(element),
      abilities: _memberAbilities(element),
      isAbstract: element.isAbstract,
      isHook:
          metadata.hasProtected ||
          metadata.hasVisibleForOverriding ||
          metadata.hasMustBeOverridden,
      inheritedFrom: inheritedFrom,
    );
  }

  Set<String> _memberAbilities(ExecutableElement element) {
    if (element is ConstructorElement) {
      return <String>{
        if (element.isConst) ApiMember.constant,
        if (_canCreate(element)) ApiMember.created,
        if (element.isGenerative && _canExtend(element.enclosingElement))
          ApiMember.superCalled,
      };
    }
    return <String>{
      if (element is GetterElement && element.variable.isConst)
        ApiMember.constant,
      if (element.enclosingElement is InstanceElement)
        element.isStatic ? ApiMember.calledOnClass : ApiMember.calledOnObject,
    };
  }

  Map<String, ApiParameter> _parameters(ExecutableElement element) {
    final Map<String, FormalParameterElement> parameters = _byKey(element);
    final Map<String, FormalParameterElement> targets = _byKey(
      _redirectionTarget(element),
    );
    return parameters.map(
      (key, parameter) => MapEntry(
        key,
        ApiParameter(
          name: parameter.displayName,
          type: _type(parameter.type),
          isRequired: parameter.isRequired,
          defaultValue: _defaultValue(targets[key] ?? parameter),
        ),
      ),
    );
  }

  Map<String, FormalParameterElement> _byKey(ExecutableElement element) {
    return <String, FormalParameterElement>{
      for (final (int index, FormalParameterElement parameter)
          in element.formalParameters.indexed)
        parameter.isNamed ? parameter.displayName : '$index': parameter,
    };
  }

  /// The constructor that runs, and that defines the default values.
  ExecutableElement _redirectionTarget(ExecutableElement element) {
    ExecutableElement target = element;
    while (target is ConstructorElement && target.isFactory) {
      final ConstructorElement? next = target.redirectedConstructor;
      if (next == null) break;
      target = next;
    }
    return target;
  }

  String? _defaultValue(FormalParameterElement parameter) {
    if (parameter.isRequired) return null;
    final DartObject? value = parameter.computeConstantValue();
    if (value == null || value.isNull) return null;
    final Object text =
        value.toBoolValue() ??
        value.toIntValue() ??
        value.toDoubleValue() ??
        value.toStringValue() ??
        value;
    return '$text';
  }

  String _label(ExecutableElement member) {
    return switch (member) {
      GetterElement() => '.${member.displayName}',
      SetterElement() => '.${member.displayName}=',
      _ => '.${member.displayName}()',
    };
  }

  String _typeParameters(List<TypeParameterElement> parameters) {
    if (parameters.isEmpty) return '';
    final Iterable<String> names = parameters.map((parameter) {
      final DartType? bound = parameter.bound;
      return bound == null
          ? parameter.displayName
          : '${parameter.displayName} extends ${_type(bound)}';
    });
    return '<${names.join(', ')}>';
  }

  String _type(DartType type) {
    final String text = type.getDisplayString();
    if (text.contains('InvalidType')) _isValid = false;
    return text;
  }

  /// Whether users can name the type [element].
  bool _isVisible(Element element) {
    if (_isHidden(element)) return false;
    return _packageOf(element) != _package ||
        _exportedNames.contains(element.displayName);
  }

  bool _isHidden(Element element) {
    return element.isPrivate ||
        element.metadata.hasInternal ||
        element.metadata.hasVisibleForTesting;
  }

  String? _packageOf(Element element) {
    final Uri? uri = element.library?.uri;
    return uri != null && uri.isScheme('package')
        ? uri.pathSegments.first
        : null;
  }
}
