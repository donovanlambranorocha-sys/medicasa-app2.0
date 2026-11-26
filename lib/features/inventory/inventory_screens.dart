import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/medicasa_controller.dart';
import '../../shared/models/medicasa_models.dart';
import '../../shared/widgets/expiration_status_badge.dart';

/// PANTALLA 9: Listado de inventario con búsqueda, filtros (Todos, Medicamentos, Botiquín),
/// distinción por lote/fecha de vencimiento y FAB '+'.
class InventoryListScreen extends StatefulWidget {
  final MedicasaController controller;
  final VoidCallback onTapAddProduct;
  final void Function(InventoryLot lot) onTapLot;

  const InventoryListScreen({
    super.key,
    required this.controller,
    required this.onTapAddProduct,
    required this.onTapLot,
  });

  @override
  State<InventoryListScreen> createState() => _InventoryListScreenState();
}

class _InventoryListScreenState extends State<InventoryListScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'all'; // 'all' | 'medication' | 'first_aid'

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final allLots = widget.controller.householdInventory.where((lot) {
      if (_selectedCategory != 'all' &&
          lot.catalogItem.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        return lot.catalogItem.displayName.toLowerCase().contains(q) ||
            (lot.lotNumber ?? '').toLowerCase().contains(q) ||
            (lot.location ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      floatingActionButton: FloatingActionButton(
        onPressed: widget.onTapAddProduct,
        backgroundColor: AppColors.turquoise,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera "Inventario"
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Inventario',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                IconButton(
                  onPressed: widget.onTapAddProduct,
                  icon: const Icon(
                    Icons.add_box_outlined,
                    color: AppColors.primaryBlue,
                  ),
                  tooltip: 'Agregar producto',
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Barra de búsqueda + icono de filtro (Pantalla 9)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: const InputDecoration(
                      hintText: 'Buscar producto...',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: const Icon(
                    Icons.filter_alt_outlined,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Filtros: Todos | Medicamentos | Botiquín (Pantalla 9)
            Row(
              children: [
                _CategoryFilterChip(
                  label: 'Todos',
                  selected: _selectedCategory == 'all',
                  onTap: () => setState(() => _selectedCategory = 'all'),
                ),
                const SizedBox(width: 8),
                _CategoryFilterChip(
                  label: 'Medicamentos',
                  selected: _selectedCategory == AppConstants.categoryMedication,
                  onTap: () => setState(
                    () => _selectedCategory = AppConstants.categoryMedication,
                  ),
                ),
                const SizedBox(width: 8),
                _CategoryFilterChip(
                  label: 'Botiquín',
                  selected: _selectedCategory == AppConstants.categoryFirstAid,
                  onTap: () => setState(
                    () => _selectedCategory = AppConstants.categoryFirstAid,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: allLots.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            size: 52,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No se encontraron productos en esta vista.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: widget.onTapAddProduct,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Registrar primer producto'),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: allLots.length,
                      padding: const EdgeInsets.only(bottom: 80),
                      itemBuilder: (context, index) {
                        final lot = allLots[index];
                        final status = lot.dynamicStatus();
                        final expText = lot.expirationDate != null
                            ? 'Vence: ${dateFmt.format(lot.expirationDate!)}'
                            : 'Sin vencimiento';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => widget.onTapLot(lot),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  ExpirationStatusDot(status: status),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          lot.catalogItem.displayName,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${lot.catalogItem.presentation}${lot.lotNumber != null ? ' · Lote: ${lot.lotNumber}' : ''}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          expText,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () {
                                          final updated = widget.controller
                                              .adjustInventoryLotQuantity(
                                                lot.id,
                                                -1,
                                              );
                                          setState(() {});
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              SnackBar(
                                                duration: const Duration(
                                                  seconds: 2,
                                                ),
                                                backgroundColor:
                                                    AppColors.primaryBlue,
                                                content: Text(
                                                  updated != null
                                                      ? 'Se descontó 1 unidad de ${lot.catalogItem.displayName} (Quedan: ${updated.quantity}).'
                                                      : '${lot.catalogItem.displayName} llegó a 0 unidades y se retiró del inventario.',
                                                ),
                                              ),
                                            );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.lightBlueCard,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Text(
                                            '-1',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryBlue,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.scaffoldBackground,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          'x${lot.quantity}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.turquoise : AppColors.surfaceWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.turquoise : AppColors.borderLight,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// PANTALLA 10: Agregar producto (búsqueda en el catálogo global y sugerencias).
class CatalogSearchScreen extends StatefulWidget {
  final MedicasaController controller;
  final void Function(CatalogItem item) onSelectCatalogItem;
  final void Function(String initialName, String category) onCreateNewProduct;

  const CatalogSearchScreen({
    super.key,
    required this.controller,
    required this.onSelectCatalogItem,
    required this.onCreateNewProduct,
  });

  @override
  State<CatalogSearchScreen> createState() => _CatalogSearchScreenState();
}

class _CatalogSearchScreenState extends State<CatalogSearchScreen> {
  String _category = AppConstants.categoryMedication;
  final _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.controller.searchGlobalCatalog(
      _queryCtrl.text,
      categoryFilter: _category,
    );

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Agregar producto'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: Column(
          children: [
            // Selector Medicamento | Botiquín (Pantalla 10)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBackground,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SegmentedTypeButton(
                      label: 'Medicamento',
                      selected: _category == AppConstants.categoryMedication,
                      onTap: () => setState(
                        () => _category = AppConstants.categoryMedication,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _SegmentedTypeButton(
                      label: 'Botiquín',
                      selected: _category == AppConstants.categoryFirstAid,
                      onTap: () => setState(
                        () => _category = AppConstants.categoryFirstAid,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _queryCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Buscar en el catálogo...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Tarjeta "¿No encuentras el producto? Crear nuevo producto" (Pantalla 10)
            InkWell(
              onTap: () =>
                  widget.onCreateNewProduct(_queryCtrl.text.trim(), _category),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.lightBlueCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white,
                      child: Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '¿No encuentras el producto?',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Crear nuevo producto',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Sugerencias del catálogo global',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: suggestions.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = suggestions[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.lightBlueCard,
                      child: Icon(
                        item.isMedication
                            ? Icons.medication_rounded
                            : Icons.medical_services_rounded,
                        color: AppColors.turquoise,
                      ),
                    ),
                    title: Text(
                      item.displayName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      '${item.presentation}${item.genericName != null ? ' · ${item.genericName}' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.add_circle_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    onTap: () => widget.onSelectCatalogItem(item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentedTypeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentedTypeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.turquoise : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// PANTALLA 11: Crear producto nuevo para el catálogo global.
class CreateCatalogProductScreen extends StatefulWidget {
  final String initialName;
  final String initialCategory;
  final void Function(CatalogItem created) onSaved;

  const CreateCatalogProductScreen({
    super.key,
    this.initialName = '',
    this.initialCategory = AppConstants.categoryMedication,
    required this.onSaved,
  });

  @override
  State<CreateCatalogProductScreen> createState() =>
      _CreateCatalogProductScreenState();
}

class _CreateCatalogProductScreenState
    extends State<CreateCatalogProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  final _genericCtrl = TextEditingController(text: 'Ibuprofeno');
  final _presentationCtrl = TextEditingController(text: 'Tabletas');
  final _concentrationCtrl = TextEditingController(text: '400 mg');
  late String _category;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.initialName.isEmpty ? 'Ibuprofeno' : widget.initialName,
    );
    _category = widget.initialCategory;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _genericCtrl.dispose();
    _presentationCtrl.dispose();
    _concentrationCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final cleanName = _nameCtrl.text.trim();
    final item = CatalogItem(
      id: 'cat_${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      normalizedName: cleanName.toLowerCase(),
      genericName: _genericCtrl.text.trim(),
      category: _category,
      presentation: _presentationCtrl.text.trim(),
      concentration: _concentrationCtrl.text.trim(),
      defaultUnit: _presentationCtrl.text.trim(),
    );
    widget.onSaved(item);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Nuevo producto'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _FieldLabel('Nombre del producto *'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _nameCtrl,
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Campo obligatorio'
                    : null,
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Nombre genérico'),
              const SizedBox(height: 6),
              TextFormField(controller: _genericCtrl),
              const SizedBox(height: 16),
              const _FieldLabel('Presentación *'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _presentationCtrl,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Campo obligatorio'
                    : null,
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Concentración'),
              const SizedBox(height: 6),
              TextFormField(controller: _concentrationCtrl),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _save,
                child: const Text('Guardar en catálogo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PANTALLA 12: Registrar en inventario (lote, cantidad, fecha de vencimiento, ubicación).
class RegisterInventoryLotScreen extends StatefulWidget {
  final CatalogItem catalogItem;
  final InventoryLot? existingLot;
  final void Function({
    required int quantity,
    required String unit,
    String? lotNumber,
    DateTime? expirationDate,
    String? location,
    String? observations,
  }) onSaveLot;

  const RegisterInventoryLotScreen({
    super.key,
    required this.catalogItem,
    this.existingLot,
    required this.onSaveLot,
  });

  @override
  State<RegisterInventoryLotScreen> createState() =>
      _RegisterInventoryLotScreenState();
}

class _RegisterInventoryLotScreenState
    extends State<RegisterInventoryLotScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _lotCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _obsCtrl;
  late String _selectedUnit;
  late DateTime _expirationDate;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingLot;
    _qtyCtrl = TextEditingController(
      text: existing != null ? '${existing.quantity}' : '20',
    );
    _lotCtrl = TextEditingController(
      text: existing?.lotNumber ?? 'L003',
    );
    _locationCtrl = TextEditingController(
      text: existing?.location ?? 'Botiquín principal',
    );
    _obsCtrl = TextEditingController(
      text: existing?.observations ?? 'Uso familiar',
    );
    _selectedUnit = existing?.unit ?? widget.catalogItem.defaultUnit;
    if (!AppConstants.unitsOfMeasure.contains(_selectedUnit)) {
      _selectedUnit = AppConstants.unitsOfMeasure.first;
    }
    _expirationDate = existing?.expirationDate ??
        DateTime.now().add(const Duration(days: 90));
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _lotCtrl.dispose();
    _locationCtrl.dispose();
    _obsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expirationDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _expirationDate = picked);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) return;

    widget.onSaveLot(
      quantity: qty,
      unit: _selectedUnit,
      lotNumber: _lotCtrl.text.trim(),
      expirationDate: _expirationDate,
      location: _locationCtrl.text.trim(),
      observations: _obsCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd/MM/yyyy');

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: Text(
          widget.existingLot == null
              ? 'Registrar en inventario'
              : 'Editar registro',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera del producto seleccionado (Pantalla 12)
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.lightBlueCard,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      widget.catalogItem.isMedication
                          ? Icons.medication_rounded
                          : Icons.medical_services_rounded,
                      color: AppColors.turquoise,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.catalogItem.displayName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          widget.catalogItem.presentation,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _FieldLabel('Cantidad *'),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _qtyCtrl,
                          keyboardType: TextInputType.number,
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            return (n == null || n <= 0) ? 'Inválida' : null;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _FieldLabel('Unidad *'),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedUnit,
                          items: AppConstants.unitsOfMeasure
                              .map(
                                (u) => DropdownMenuItem(
                                  value: u,
                                  child: Text(
                                    u,
                                    style: const TextStyle(fontSize: 13.5),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedUnit = v);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Lote'),
              const SizedBox(height: 6),
              TextFormField(controller: _lotCtrl),
              const SizedBox(height: 16),
              const _FieldLabel('Fecha de vencimiento *'),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(
                      Icons.calendar_today_outlined,
                      size: 19,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  child: Text(
                    dateFmt.format(_expirationDate),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Ubicación'),
              const SizedBox(height: 6),
              TextFormField(controller: _locationCtrl),
              const SizedBox(height: 16),
              const _FieldLabel('Observaciones'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _obsCtrl,
                maxLines: 2,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _submit,
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PANTALLA 13: Detalle del producto/lote con opción de descontar dosis (-1 / +1), editar y eliminar.
class ProductLotDetailScreen extends StatefulWidget {
  final InventoryLot lot;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final InventoryLot? Function(int delta)? onAdjustQuantity;

  const ProductLotDetailScreen({
    super.key,
    required this.lot,
    required this.onEdit,
    required this.onDelete,
    this.onAdjustQuantity,
  });

  @override
  State<ProductLotDetailScreen> createState() => _ProductLotDetailScreenState();
}

class _ProductLotDetailScreenState extends State<ProductLotDetailScreen> {
  late InventoryLot _currentLot;

  @override
  void initState() {
    super.initState();
    _currentLot = widget.lot;
  }

  void _handleDelta(int delta) {
    if (widget.onAdjustQuantity == null) return;
    final updated = widget.onAdjustQuantity!(delta);
    if (updated == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _currentLot = updated);
  }

  @override
  Widget build(BuildContext context) {
    final lot = _currentLot;
    final dateFmt = DateFormat('dd MMM yyyy');
    final status = lot.dynamicStatus();

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Detalle del producto'),
        actions: [
          IconButton(
            onPressed: widget.onEdit,
            icon: const Icon(Icons.edit_outlined, color: AppColors.primaryBlue),
            tooltip: 'Editar lote',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.lightBlueCard,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    lot.catalogItem.isMedication
                        ? Icons.medication_rounded
                        : Icons.medical_services_rounded,
                    color: AppColors.turquoise,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lot.catalogItem.displayName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        lot.catalogItem.presentation,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ExpirationStatusBannerCard(
              status: status,
              subtitle: lot.expirationDate != null
                  ? 'Vencimiento: ${dateFmt.format(lot.expirationDate!)}'
                  : 'Sin fecha de vencimiento',
            ),
            const SizedBox(height: 14),
            // Control rápido para restar/sumar unidades ("Hoy tomé una")
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.lightBlueCard.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Control de consumo diario',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                        Text(
                          'Descuenta cuando tomes o uses una unidad',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _handleDelta(-1),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      side: const BorderSide(color: AppColors.primaryBlue),
                    ),
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                    label: const Text(
                      'Tomé 1 (-1)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => _handleDelta(1),
                    icon: const Icon(
                      Icons.add_circle_rounded,
                      color: AppColors.turquoise,
                    ),
                    tooltip: 'Sumar 1 unidad',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _DetailRow(
              icon: Icons.inventory_2_outlined,
              label: 'Cantidad disponible',
              value: '${lot.quantity} ${lot.unit.toLowerCase()}',
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.qr_code_rounded,
              label: 'Lote',
              value: lot.lotNumber ?? 'Sin lote',
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.event_outlined,
              label: 'Vencimiento',
              value: lot.expirationDate != null
                  ? dateFmt.format(lot.expirationDate!)
                  : 'No aplica',
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.place_outlined,
              label: 'Ubicación',
              value: lot.location ?? 'Botiquín principal',
            ),
            const Divider(height: 24),
            const Row(
              children: [
                Icon(
                  Icons.notes_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                SizedBox(width: 8),
                Text(
                  'Observaciones',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              lot.observations ?? 'Sin observaciones registradas.',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            // Botones inferiores idénticos a la Pantalla 13: Cancelar | Eliminar
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      side: const BorderSide(color: AppColors.borderLight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: const Text(
                      'Cancelar',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Eliminar lote'),
                          content: Text(
                            '¿Deseas retirar ${lot.catalogItem.displayName} (Lote ${lot.lotNumber ?? '-'}) del inventario? Se cancelarán sus alertas pendientes.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancelar'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.criticalRed,
                                minimumSize: const Size(90, 40),
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Eliminar'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        widget.onDelete();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.criticalRed,
                      minimumSize: const Size(0, 48),
                    ),
                    child: const Text('Eliminar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}
