<!--
  Plan-Catalogo-Cotizaciones V1 — una cotización: cliente, responsable, ligas
  (oportunidad y caso de origen), partidas del catálogo o libres con descuento e
  impuesto, totales, vigencia y condiciones. Arriba, su estado y las acciones:
  enviar al cliente (por su conversación), copiar o abrir el enlace, marcar
  ganada / perdida / pospuesta / cancelada, reabrir, nueva versión.
  Nueva: /tickets/quotes/new?contact_id=&opportunity_id=&origin_ticket_id=
  Impuestos de Productos y servicios › Parámetros: «Imp.» se elige de la lista; las retenciones de cada partida
  (Ret. IVA, Ret. ISR…) se restan del total solo con «Aplicar retenciones» (se marca sola si el cliente es
  persona moral: RFC de 12).
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import QuotesAPI from 'dashboard/api/quotes';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import QuoteFormatsAPI from 'dashboard/api/quoteFormats';
import PaymentTermsAPI from 'dashboard/api/paymentTerms';
import GeneralConditionsAPI from 'dashboard/api/generalConditions';
import ContactAPI from 'dashboard/api/contacts';
import CaseTicketsAPI from 'dashboard/api/caseTickets';
import Spinner from 'shared/components/Spinner.vue';
import CatalogPicker from '../catalog/CatalogPicker.vue';
import ExchangeRates from './ExchangeRates.vue';
import { catalogRates, convert, localCode, neededCodes } from './quoteExchange';
import QuoteStatusChip from './QuoteStatusChip.vue';
import QuoteOutcomeModal from './QuoteOutcomeModal.vue';
import QuoteMilestones from './QuoteMilestones.vue'; // Plan-Organizador-Sectores F1.6
import { formatMoney } from 'dashboard/helper/caseCommercial';
import {
  areaLevel,
  canDo,
  getUserAccess,
  isDistributor,
} from 'dashboard/helper/accessHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { backKind, backPath, backQuery } from '../backLink';
import OrganizationContactFields from 'dashboard/views/organizations/OrganizationContactFields.vue';

const round = value => Math.round((Number(value) || 0) * 100) / 100;

const SHOW_MILESTONES = false;

export default {
  name: 'QuoteEditor',
  components: {
    Spinner,
    CatalogPicker,
    ExchangeRates,
    QuoteStatusChip,
    QuoteOutcomeModal,
    OrganizationContactFields,
    QuoteMilestones,
  },
  props: {
    quoteId: { type: Number, default: null },
  },
  data() {
    return {
      quote: null,
      loading: !!this.quoteId,
      saving: false,
      form: this.blankForm(),
      loadingQuote: false,
      freeMode: false, // «Nuevo no catalogado»: el campo es texto libre (si no, buscar en el catálogo)
      freeText: '',
      addingFree: false,
      addMenu: false, // el ⋮ junto a la búsqueda
      convertOpen: false, // «Convertir a catalogado»: la lista de no catalogados de la cotización
      items: [],
      openOpportunities: [],
      outcomeStatus: null,
      showMore: false,
      showResult: false, // «Resultado ▾»
      prompt: null,
      taxes: [], // Productos y servicios › Parámetros: trasladados y retenciones
      currencies: [], // Catálogos › Organizaciones › Monedas (con clave ISO)
      priceLists: [], // Migración CRM Zeus: las listas de precios
      formats: [], // Cotizaciones › Formatos
      paymentTerms: [], // Catálogos › Condiciones de pago
      generalConditions: [], // Catálogos › Condiciones generales
    };
  },
  computed: {
    ...mapGetters({
      agents: 'agents/getAgents',
      caseSettings: 'caseTickets/getCaseSettings',
      currentUser: 'getCurrentUser',
      currentAccountId: 'getCurrentAccountId',
    }),
    // Rol «Distribuidor» (2026-12-03): cotiza con su lista; no cambia el precio, la condición de pago ni la general,
    // ni agrega conceptos libres (el servidor también lo cumple: Distributors). El formato sí lo elige (2026-12-08).
    distributorAccess() {
      const access = getUserAccess(this.currentUser, this.currentAccountId);
      return isDistributor(access) ? access : null;
    },
    distributor() {
      return !!this.distributorAccess;
    },
    // El responsable solo lo cambia quien tiene «Asignar a otra persona» (2026-12-15; el servidor también lo cumple).
    canReassign() {
      return canDo(
        getUserAccess(this.currentUser, this.currentAccountId),
        'reassign'
      );
    },
    // Precio variable (2026-12-08): con «Cambiar precios» en su rol cambia cualquier precio; sin él, solo los productos
    // con «Precio variable» (Quotes::PriceGuard; el servidor también lo cumple).
    // «Convertir a catalogado»: quien edita el catálogo (Ventas en «Todo»; el Administrador siempre).
    canCatalog() {
      const access = getUserAccess(this.currentUser, this.currentAccountId);
      return (
        access.role === 'administrator' || areaLevel(access, 'sales') === 'all'
      );
    },
    canChangePrices() {
      return canDo(
        getUserAccess(this.currentUser, this.currentAccountId),
        'change_prices'
      );
    },
    // Plan-Organizador-Sectores F1.6 — esquema de cobro (con la capacidad «Cobro por hitos»). Oculto por ahora
    // (2026-12-09, no se usa todavía): SHOW_MILESTONES = true para volver a mostrarlo.
    showMilestones() {
      return (
        SHOW_MILESTONES &&
        !this.isNew &&
        !!this.quote &&
        this.$store.getters['accounts/hasCapability'](
          this.$route.params.accountId,
          'milestones'
        )
      );
    },
    isNew() {
      return !this.quoteId;
    },
    // El formato elegido o, si no hay, el predeterminado.
    formatValue() {
      const chosen = this.form.quote_format_id;
      if (chosen) return String(chosen);
      const def = this.formats.find(f => f.is_default);
      return def ? String(def.id) : '';
    },
    // Campo «Oportunidad»: '' = sin oportunidad, un id, o 'new' (crearla).
    // Ya cerrada (ganada, perdida, cancelada) solo se muestra: su monto y su
    // resultado ya pasaron a la oportunidad.
    opportunityLocked() {
      return (
        !!this.quote && ['won', 'lost', 'cancelled'].includes(this.quote.status)
      );
    },
    opportunityRequired() {
      return !!(
        this.caseSettings && this.caseSettings.quotes_require_opportunity
      );
    },
    opportunityOptions() {
      const list = [...this.openOpportunities];
      const current = this.quote && this.quote.opportunity;
      if (current && !list.some(opp => opp.id === current.id))
        list.unshift(current);
      return list;
    },
    // Abierta desde un caso o la conversación (`?back=`): «Volver» regresa ahí.
    returnPath() {
      return backPath(this.$route);
    },
    backRoute() {
      return (
        this.returnPath || {
          name: 'gestorTickets_quotes',
          params: { accountId: this.$route.params.accountId },
        }
      );
    },
    backLabel() {
      return this.returnPath
        ? this.$t(`CASE_TICKETS.BACK_TO.${backKind(this.returnPath)}`)
        : this.$t('QUOTES.TITLE');
    },
    // Se conserva al pasar a la cotización guardada o a su nueva versión.
    keepBack() {
      return this.returnPath ? { back: this.returnPath } : {};
    },
    editable() {
      return this.isNew || (this.quote && this.quote.editable);
    },
    amountsHidden() {
      return !!this.quote && this.quote.total === null;
    },
    totals() {
      let gross = 0;
      let net = 0;
      let tax = 0;
      let withheld = 0;
      this.items.forEach(item => {
        const lineGross =
          (Number(item.quantity) || 0) * (Number(item.unit_price) || 0);
        const lineNet = round(
          lineGross * (1 - (Number(item.discount_percent) || 0) / 100)
        );
        gross += lineGross;
        net += lineNet;
        tax += round((lineNet * this.allTaxPercent(item)) / 100);
        if (this.form.apply_withholdings) {
          (item.withholdings || []).forEach(row => {
            withheld += round((lineNet * Number(row.percent)) / 100);
          });
        }
      });
      return {
        subtotal: round(gross),
        discount: round(gross - net),
        tax: round(tax),
        withheld: round(withheld),
        total: round(net + tax - withheld),
      };
    },
    // «Resultado ▾»: ganar, perder, posponer, cancelar; y reanudar (pospuesta) o reabrir (perdida o cancelada).
    resultActions() {
      if (!this.quote) return [];
      const s = this.quote.status;
      if (s === 'postponed') return [...this.statusActions, 'resume'];
      if (['lost', 'cancelled'].includes(s)) return ['reopen'];
      return this.statusActions;
    },
    statusActions() {
      if (!this.quote) return [];
      const s = this.quote.status;
      const list = [];
      if (['draft', 'sent', 'postponed'].includes(s)) list.push('won', 'lost');
      if (['draft', 'sent'].includes(s)) list.push('postponed');
      if (['draft', 'sent', 'postponed'].includes(s)) list.push('cancelled');
      return list;
    },
    defaultTax() {
      return (this.caseSettings && this.caseSettings.default_tax_percent) || 0;
    },
    // La moneda: las activas del catálogo (con clave) y la que ya trae la cotización aunque no esté ahí.
    currencyOptions() {
      const list = this.currencies.filter(c => c.iso_code && c.active);
      const code = (this.form.currency || '').toUpperCase();
      if (!code || list.some(c => c.iso_code === code)) return list;
      return [...list, { id: `iso-${code}`, iso_code: code, name: '' }];
    },
    // Tipo de cambio (2026-12-08): la moneda local, la de la cotización y las extranjeras que entran.
    localCurrency() {
      return localCode(this.currencies, this.defaultCurrencyCode);
    },
    quoteCurrency() {
      return (this.form.currency || this.defaultCurrencyCode).toUpperCase();
    },
    rateCodes() {
      return neededCodes(this.quoteCurrency, this.items, this.localCurrency);
    },
    defaultCurrencyCode() {
      const row = this.currencies.find(c => c.is_default && c.iso_code);
      return (
        (row && row.iso_code) ||
        (this.caseSettings && this.caseSettings.default_currency) ||
        'MXN'
      );
    },
    transferTaxes() {
      return this.taxes.filter(tax => tax.kind !== 'withholding');
    },
    withholdingRates() {
      return this.taxes.filter(tax => tax.kind === 'withholding' && tax.active);
    },
    // El formato elegido o el de por omisión (sus condiciones salen si la cotización no trae).
    currentFormat() {
      return (
        this.formats.find(f => f.id === Number(this.form.quote_format_id)) ||
        this.formats.find(f => f.is_default) ||
        null
      );
    },
    termsPlaceholder() {
      const text =
        this.currentFormat &&
        this.currentFormat.settings.terms &&
        this.currentFormat.settings.terms.text;
      return text || this.$t('QUOTES.EDITOR.TERMS_PLACEHOLDER');
    },
    defaultRate() {
      return this.transferTaxes.find(tax => tax.is_default) || null;
    },
    // Condiciones: si el formato trae las suyas (o tiene apagado el bloque Condiciones), la condición general y el
    // texto libre se bloquean: se imprimen las del formato (o ninguna). Las enviadas antes de esto (terms_legacy) no.
    termsLock() {
      const format = this.currentFormat;
      if (!format || (this.quote && this.quote.terms_legacy)) return null;
      const block = (format.settings.blocks || []).find(b => b.key === 'terms');
      if (block && !block.on) return 'BLOCK_OFF';
      const text = format.settings.terms && format.settings.terms.text;
      return text && text.trim() ? 'FORMAT_TERMS' : null;
    },
    generalConditionOptions() {
      const list = this.generalConditions.filter(c => c.active);
      const id = Number(this.form.general_condition_id);
      const current = this.generalConditions.find(c => c.id === id);
      if (!id || list.some(c => c.id === id)) return list;
      return [...list, current || { id, title: '—' }];
    },
    // Lo que se imprime de la elegida: la copia de la cotización si ya no es borrador; si no, la del catálogo.
    generalConditionText() {
      const id = Number(this.form.general_condition_id);
      if (!id) return '';
      const keep =
        this.quote &&
        this.quote.status !== 'draft' &&
        this.quote.general_condition_id === id;
      if (keep) return this.quote.general_condition_text || '';
      const current = this.generalConditions.find(c => c.id === id);
      return current ? current.body : '';
    },
    // Las activas y, si la cotización trae una que ya no está activa (o se borró), esa también con su nombre.
    paymentTermOptions() {
      const list = this.paymentTerms.filter(term => term.active);
      const id = Number(this.form.payment_term_id);
      if (!id || list.some(term => term.id === id)) return list;
      const current = this.paymentTerms.find(term => term.id === id);
      const name =
        (this.quote && this.quote.payment_term_name) ||
        (current && current.name) ||
        '—';
      return [...list, { id, name }];
    },
  },
  watch: {
    // Distribuidor: la cotización nueva nace con su lista (data() corre antes que los computed).
    distributorAccess: {
      immediate: true,
      handler(access) {
        if (access && !this.form.price_list_id)
          this.form.price_list_id = access.price_list_id || '';
      },
    },
    quoteId: 'load',
    // Otra moneda: las partidas del catálogo se vuelven a convertir desde su precio de origen.
    'form.currency'() {
      if (this.loadingQuote) return;
      this.reconvert();
    },
    'form.organization': 'fetchWithholdingsDefault',
  },
  mounted() {
    if (!this.agents.length) this.$store.dispatch('agents/get');
    this.$store.dispatch('caseTickets/fetchSettings');
    this.fetchTaxes();
    this.fetchFormats();
    this.fetchPaymentTerms();
    this.fetchGeneralConditions();
    this.load();
  },
  methods: {
    blankForm() {
      // Se llama desde data(): aquí todavía no hay computed, se lee el store directo.
      const { getCurrentUser: user, getCurrentAccountId: accountId } =
        this.$store.getters;
      const ownOnly = !canDo(getUserAccess(user, accountId), 'reassign');
      return {
        contact: null,
        organization: null, // Plan-Organizaciones O2
        assignee_id: ownOnly && user ? user.id : '',
        currency: '',
        valid_until: '',
        terms: '',
        notes: '',
        opportunity_id: '',
        origin_ticket_id: '',
        apply_withholdings: false,
        quote_format_id: '',
        payment_term_id: '',
        general_condition_id: '',
        exchange_rates: {}, // tipo de cambio (quoteExchange)
        price_list_id:
          (this.distributorAccess && this.distributorAccess.price_list_id) ||
          '',
      };
    },
    async fetchGeneralConditions() {
      try {
        const { data } = await GeneralConditionsAPI.list();
        this.generalConditions = data.general_conditions || [];
      } catch {
        this.generalConditions = [];
      }
    },
    async fetchFormats() {
      try {
        const { data } = await QuoteFormatsAPI.list();
        this.formats = data.formats || [];
      } catch {
        this.formats = [];
      }
    },
    async fetchPaymentTerms() {
      try {
        const { data } = await PaymentTermsAPI.list();
        this.paymentTerms = data.payment_terms || [];
      } catch {
        this.paymentTerms = [];
      }
      this.applyDefaultPaymentTerm();
    },
    // Cotización nueva sin cliente todavía: la predeterminada de la cuenta (con cliente, la suya: fetchWithholdingsDefault).
    applyDefaultPaymentTerm() {
      if (!this.isNew || this.form.payment_term_id) return;
      const term = this.paymentTerms.find(t => t.is_default && t.active);
      if (term) this.form.payment_term_id = term.id;
    },
    async fetchTaxes() {
      try {
        const { data } = await CatalogItemsAPI.parameters();
        this.taxes = data.taxes || [];
        this.priceLists = data.price_lists || [];
        this.currencies = data.currencies || [];
        // Cotización nueva: nace con los tipos de cambio del catálogo de Monedas.
        if (this.isNew && !Object.keys(this.form.exchange_rates || {}).length)
          this.form.exchange_rates = catalogRates(this.currencies);
      } catch {
        this.taxes = []; // sin lista: «Imp. %» se escribe a mano
      }
    },
    // Retenciones: se marca sola si el cliente (o su organización) es persona moral. La condición de pago: la del
    // cliente o, si no tiene, la predeterminada de la cuenta.
    async fetchWithholdingsDefault() {
      if (!this.isNew || !this.form.contact) return;
      try {
        const { data } = await QuotesAPI.withholdingsDefault({
          contact_id: this.form.contact.id,
          organization_id: this.form.organization && this.form.organization.id,
        });
        this.form.apply_withholdings = !!data.apply;
        this.form.payment_term_id = data.payment_term_id || '';
      } catch {
        // se queda como está
      }
    },
    // La opción del select «Imp.»: su impuesto de la lista o «custom» (un % escrito antes de las listas).
    taxKey(item) {
      const rate = this.transferTaxes.find(tax => tax.id === item.tax_rate_id);
      return rate ? rate.id : 'custom';
    },
    setTax(item, value) {
      const rate = this.transferTaxes.find(tax => tax.id === Number(value));
      if (!rate) return;
      this.$set(item, 'tax_rate_id', rate.id);
      item.tax_percent = rate.exempt ? 0 : rate.percent;
    },
    addWithholding(item, value) {
      const rate = this.withholdingRates.find(tax => tax.id === Number(value));
      const list = item.withholdings || [];
      if (!rate || list.some(row => row.id === rate.id)) return;
      this.$set(item, 'withholdings', [
        ...list,
        { id: rate.id, name: rate.name, percent: rate.percent },
      ]);
    },
    removeWithholding(item, index) {
      item.withholdings.splice(index, 1);
    },
    money(value) {
      if (value === null || value === undefined) return '—';
      const currency =
        this.form.currency ||
        (this.caseSettings && this.caseSettings.default_currency);
      return formatMoney(value, currency);
    },
    async load() {
      if (this.isNew) {
        await this.prefillNew();
        return;
      }
      this.loading = true;
      try {
        const { data } = await QuotesAPI.show(this.quoteId);
        this.apply(data.quote);
      } catch {
        useAlert(this.$t('QUOTES.EDITOR.ERROR'));
      } finally {
        this.loading = false;
      }
    },
    apply(quote) {
      this.quote = quote;
      this.loadingQuote = true; // al abrirla no se vuelven a convertir sus precios guardados
      this.form = {
        contact: quote.contact,
        organization: quote.organization || null,
        assignee_id: quote.assignee ? quote.assignee.id : '',
        currency: quote.currency,
        valid_until: quote.valid_until || '',
        terms: quote.terms || '',
        notes: quote.notes || '',
        opportunity_id: quote.opportunity ? quote.opportunity.id : '',
        origin_ticket_id: quote.origin_ticket ? quote.origin_ticket.id : '',
        apply_withholdings: !!quote.apply_withholdings,
        quote_format_id: quote.quote_format_id || '',
        payment_term_id: quote.payment_term_id || '',
        general_condition_id: quote.general_condition_id || '',
        exchange_rates: { ...(quote.exchange_rates || {}) },
        // Distribuidor: siempre la lista de su cuenta (el servidor también la pone al guardar).
        price_list_id:
          (this.distributorAccess && this.distributorAccess.price_list_id) ||
          quote.price_list_id ||
          '',
      };
      this.items = (quote.items || []).map(item => ({
        ...item,
        withholdings: item.withholdings || [],
        extra_taxes: item.extra_taxes || [],
        components: item.components || [],
      }));
      this.$nextTick(() => {
        this.loadingQuote = false;
      });
      // Distribuidor con una cotización que traía otra lista (o ninguna): las partidas toman los precios de la suya.
      if (
        this.distributor &&
        this.editable &&
        Number(this.form.price_list_id) !== Number(quote.price_list_id)
      )
        this.changePriceList();
      if (quote.contact && !this.opportunityLocked)
        this.fetchOpenOpportunities(quote.contact.id);
    },
    async prefillNew() {
      const {
        contact_id: contactId,
        opportunity_id: oppId,
        origin_ticket_id: originId,
      } = this.$route.query;
      this.form = this.blankForm();
      this.items = [];
      this.quote = null;
      this.form.opportunity_id = oppId || '';
      this.form.origin_ticket_id = originId || '';
      this.applyDefaultPaymentTerm();
      if (contactId) {
        try {
          const { data } = await ContactAPI.show(contactId);
          this.form.contact = { id: data.payload.id, name: data.payload.name };
          this.fetchOpenOpportunities(data.payload.id);
          if (!oppId && this.opportunityRequired)
            this.form.opportunity_id = 'new';
        } catch {
          this.form.contact = null;
        }
      }
    },
    async fetchOpenOpportunities(contactId) {
      try {
        const { data } = await CaseTicketsAPI.getAll({
          contact_id: contactId,
          case_class: 'commercial',
          status: 'pending',
          per_page: 50,
        });
        this.openOpportunities = data.case_tickets || [];
      } catch {
        this.openOpportunities = [];
      }
    },
    chooseContact(contact) {
      this.form.contact = { id: contact.id, name: contact.name };
      this.form.opportunity_id = this.opportunityRequired ? 'new' : '';
      this.fetchOpenOpportunities(contact.id);
      this.$nextTick(this.fetchWithholdingsDefault);
    },
    clearContact() {
      this.form.contact = null;
      this.form.opportunity_id = '';
      this.openOpportunities = [];
    },
    // Cotización ya guardada: el cambio se aplica al momento.
    changeOpportunity(value) {
      this.form.opportunity_id = value;
      if (this.isNew) return;
      if (value === 'new') this.linkOpportunity({ create: true });
      else this.linkOpportunity(value ? { opportunity_id: value } : {});
    },
    addCatalogItem(item) {
      if (!this.form.currency && !this.items.length)
        this.form.currency = item.currency;
      // Productos y servicios › Parámetros: su impuesto y, si el precio ya lo incluye, sin él.
      // Migración CRM Zeus: el de la lista de precios de la cotización, si tiene. En otra moneda, convertido.
      const source = this.listPrice(item);
      const sourceCurrency = this.sourceCurrency(item);
      const price = this.toQuoteCurrency(source, sourceCurrency);
      if (price === null) {
        useAlert(
          this.$t('QUOTES.EDITOR.EXCHANGE_NEEDED', {
            code: sourceCurrency,
            to: this.quoteCurrency,
          })
        );
        return;
      }
      this.items.push({
        ...this.catalogFields(item),
        quantity: 1,
        unit_price: price,
        source_currency: sourceCurrency,
        source_unit_price: source,
        discount_percent: 0,
      });
    },
    // La moneda del precio: la del renglón de la lista de la cotización o la del producto.
    sourceCurrency(item) {
      const listId = Number(this.form.price_list_id);
      const row = listId
        ? (item.prices || []).find(p => p.price_list_id === listId)
        : null;
      return ((row && row.currency) || item.currency || this.quoteCurrency)
        .toString()
        .toUpperCase();
    },
    toQuoteCurrency(amount, from) {
      return convert(
        amount,
        from,
        this.quoteCurrency,
        this.form.exchange_rates,
        this.localCurrency
      );
    },
    // Moneda o tipo de cambio nuevos: cada partida con precio de origen se vuelve a convertir.
    reconvert() {
      this.items.forEach(item => {
        if (!item.source_currency || item.source_unit_price == null) return;
        const price = this.toQuoteCurrency(
          item.source_unit_price,
          item.source_currency
        );
        if (price !== null) item.unit_price = price;
      });
    },
    // «Convertido de $1,000.00 MXN · T.C. 17.50» bajo la partida en otra moneda.
    convertedNote(item) {
      if (!item.source_currency || item.source_currency === this.quoteCurrency)
        return '';
      const code =
        item.source_currency === this.localCurrency
          ? this.quoteCurrency
          : item.source_currency;
      return this.$t('QUOTES.EDITOR.CONVERTED_FROM', {
        amount: formatMoney(item.source_unit_price, item.source_currency),
        rate: (this.form.exchange_rates || {})[code] || '—',
      });
    },
    // Lo que una partida toma de su producto del catálogo. «No catalogado»: su precio siempre se puede cambiar.
    catalogFields(item) {
      const uncatalogued = item.catalog_status === 'uncatalogued';
      return {
        price_locked:
          !this.canChangePrices && !item.variable_price && !uncatalogued,
        uncatalogued,
        catalog_item_id: item.id,
        description: item.name,
        kind: item.kind,
        unit: item.unit,
        tax_percent: item.tax_percent ?? this.defaultTax,
        tax_rate_id:
          item.tax_rate_id || (this.defaultRate && this.defaultRate.id),
        withholdings: item.withholdings || [],
        extra_taxes: item.extra_taxes || [],
        // El kit sale desglosado: sus componentes sin precio (el precio es el del kit).
        components: item.is_kit ? item.components || [] : [],
      };
    },
    // ⋮ junto a la búsqueda (2026-12-08): «Nuevo no catalogado» y «Convertir a catalogado».
    newUncatalogued() {
      this.addMenu = false;
      this.convertOpen = false;
      this.freeMode = true;
      this.freeText = '';
      this.$nextTick(() => this.$refs.freeText && this.$refs.freeText.focus());
    },
    // Se graba en el catálogo como «No catalogado» (así se encuentra en la búsqueda) y entra como partida; el campo
    // vuelve a «Buscar en el catálogo…».
    async addFreeFromForm() {
      const text = this.freeText.trim();
      if (!text || this.addingFree) return;
      this.addingFree = true;
      try {
        const { data } = await CatalogItemsAPI.createUncatalogued({
          description: text,
          tax_rate_id: this.defaultRate && this.defaultRate.id,
        });
        this.addCatalogItem(data.catalog_item);
        this.freeMode = false;
        this.freeText = '';
      } catch (e) {
        useAlert(
          (e.response && e.response.data && e.response.data.error) ||
            this.$t('QUOTES.EDITOR.UNCATALOGUED_ERROR')
        );
      } finally {
        this.addingFree = false;
      }
    },
    isFreeLine(item) {
      return !item.catalog_item_id || !!item.uncatalogued;
    },
    // Las partidas «No catalogado» de esta cotización (para «Convertir a catalogado»), una por producto.
    uncataloguedLines() {
      const seen = new Set();
      return this.items.filter(item => {
        if (!item.uncatalogued || seen.has(item.catalog_item_id)) return false;
        seen.add(item.catalog_item_id);
        return true;
      });
    },
    openConvert() {
      this.addMenu = false;
      this.freeMode = false;
      this.convertOpen = true;
    },
    // Pasa a catalogado el MISMO producto (si no tenía precio, con el de la partida); todas sus partidas lo reflejan.
    async convertLine(line) {
      try {
        if (Number(line.unit_price) > 0)
          await CatalogItemsAPI.update(line.catalog_item_id, {
            catalog_item: { price: line.unit_price, unit: line.unit },
          });
        await CatalogItemsAPI.catalog(line.catalog_item_id);
        this.items.forEach(item => {
          if (item.catalog_item_id === line.catalog_item_id)
            this.$set(item, 'uncatalogued', false);
        });
        useAlert(
          this.$t('QUOTES.EDITOR.CONVERTED', { name: line.description })
        );
        if (!this.uncataloguedLines().length) this.convertOpen = false;
      } catch (e) {
        useAlert(this.$t('QUOTES.EDITOR.CONVERT_ERROR'));
      }
    },
    listPrice(item) {
      const listId = Number(this.form.price_list_id);
      const row = listId
        ? (item.prices || []).find(p => p.price_list_id === listId)
        : null;
      if (row) return row.quote_price;
      return item.quote_price ?? item.price;
    },
    // Al cambiar la lista, las partidas del catálogo toman su precio (o el de venta si la lista no lo tiene).
    async changePriceList() {
      const ids = [
        ...new Set(this.items.map(i => i.catalog_item_id).filter(Boolean)),
      ];
      if (!ids.length) return;
      try {
        const { data } = await CatalogItemsAPI.search({
          ids: ids.join(','),
          active: 'all',
        });
        const byId = {};
        (data.catalog_items || []).forEach(row => {
          byId[row.id] = row;
        });
        this.items.forEach(item => {
          const product = byId[item.catalog_item_id];
          if (!product) return;
          // El precio de la nueva lista, en su moneda, convertido a la de la cotización.
          item.source_unit_price = this.listPrice(product);
          item.source_currency = this.sourceCurrency(product);
          const price = this.toQuoteCurrency(
            item.source_unit_price,
            item.source_currency
          );
          if (price !== null) item.unit_price = price;
        });
      } catch {
        // se quedan los precios que tenían
      }
    },
    allTaxPercent(item) {
      return (item.extra_taxes || []).reduce(
        (sum, tax) => sum + (Number(tax.percent) || 0),
        Number(item.tax_percent) || 0
      );
    },
    // Cuántos van del componente: por kit × cantidad del kit.
    componentQuantity(item, part) {
      const perKit = Number(part.per_kit);
      if (!perKit) return Number(part.quantity) || 0;
      return round(perKit * (Number(item.quantity) || 0) * 1000) / 1000;
    },
    replaceComponent(part, product) {
      if (product.is_kit) return;
      Object.assign(part, {
        catalog_item_id: product.id,
        name: product.name,
        sku: product.sku,
        unit: product.unit,
      });
      this.$set(part, 'picking', false);
    },
    addFreeItem(text, toCatalog = false) {
      this.items.push({
        catalog_item_id: null,
        description: text,
        kind: null,
        unit: '',
        quantity: 1,
        unit_price: 0,
        discount_percent: 0,
        tax_percent: this.defaultRate
          ? this.defaultRate.percent
          : this.defaultTax,
        tax_rate_id: this.defaultRate && this.defaultRate.id,
        withholdings: [],
        extra_taxes: [],
        components: [],
        add_to_catalog: toCatalog, // Migración CRM Zeus: «por catalogar» (se elige en «Captura libre»)
      });
    },
    lineTotal(item) {
      const net = round(
        (Number(item.quantity) || 0) *
          (Number(item.unit_price) || 0) *
          (1 - (Number(item.discount_percent) || 0) / 100)
      );
      return round(net + (net * this.allTaxPercent(item)) / 100);
    },
    removeItem(index) {
      this.items.splice(index, 1);
    },
    payload() {
      const {
        contact,
        organization,
        opportunity_id: opportunityId,
        ...rest
      } = this.form;
      const create = opportunityId === 'new';
      return {
        quote: {
          ...rest,
          contact_id: contact && contact.id,
          organization_id: organization && organization.id,
          opportunity_id: create ? '' : opportunityId,
        },
        create_opportunity: create,
        items: this.items.map(item => ({
          catalog_item_id: item.catalog_item_id,
          description: item.description,
          kind: item.kind,
          unit: item.unit,
          quantity: item.quantity,
          unit_price: item.unit_price,
          discount_percent: item.discount_percent,
          tax_percent: item.tax_percent,
          tax_rate_id: item.tax_rate_id || null,
          source_currency: item.source_currency || null,
          source_unit_price: item.source_unit_price ?? null,
          withholdings: item.withholdings || [],
          extra_taxes: item.extra_taxes || [],
          components: (item.components || []).map(part => ({
            catalog_item_id: part.catalog_item_id,
            name: part.name,
            sku: part.sku,
            unit: part.unit,
            per_kit: part.per_kit,
            quantity: this.componentQuantity(item, part),
            replaceable: part.replaceable,
            units_editable: part.units_editable,
          })),
          add_to_catalog: !!item.add_to_catalog,
        })),
      };
    },
    async save() {
      if (!this.form.contact) {
        useAlert(this.$t('QUOTES.EDITOR.REQUIRE_CONTACT'));
        return null;
      }
      if (!this.items.length) {
        useAlert(this.$t('QUOTES.EDITOR.REQUIRE_ITEMS'));
        return null;
      }
      this.saving = true;
      try {
        const { data } = this.isNew
          ? await QuotesAPI.createQuote(this.payload())
          : await QuotesAPI.updateQuote(this.quoteId, this.payload());
        useAlert(this.$t('QUOTES.EDITOR.SAVED'));
        if (this.isNew) {
          this.$router.replace({
            name: 'gestorTickets_quote',
            params: {
              accountId: this.$route.params.accountId,
              id: data.quote.id,
            },
            query: this.keepBack,
          });
        } else {
          this.apply(data.quote);
        }
        return data.quote;
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('QUOTES.EDITOR.ERROR')
        );
        return null;
      } finally {
        this.saving = false;
      }
    },
    async run(request, okMessage) {
      try {
        const { data } = await request();
        if (data.quote) this.apply(data.quote);
        if (okMessage) useAlert(okMessage);
        if (data.prompt === 'all_closed') this.prompt = data.prompt;
        return data;
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('QUOTES.EDITOR.ERROR')
        );
        return null;
      }
    },
    deliver() {
      return this.run(
        () => QuotesAPI.deliver(this.quote.id),
        this.$t('QUOTES.ACTIONS.SENT_OK')
      );
    },
    markSent() {
      return this.run(() => QuotesAPI.transition(this.quote.id, 'sent'));
    },
    reopen() {
      return this.run(() => QuotesAPI.transition(this.quote.id, 'reopen'));
    },
    // Pospuesta → Enviada (el servidor lo permite; también retoma la oportunidad).
    resume() {
      return this.run(() => QuotesAPI.transition(this.quote.id, 'sent'));
    },
    async copyLink() {
      await copyTextToClipboard(this.quote.public_url);
      useAlert(this.$t('QUOTES.ACTIONS.LINK_COPIED'));
    },
    runResult(action) {
      this.showResult = false;
      if (action === 'resume') this.resume();
      else if (action === 'reopen') this.reopen();
      else this.outcomeStatus = action;
    },
    // Vista previa / PDF: si se puede editar, primero guarda (así se ve lo capturado; en una nueva, la crea en
    // borrador). La ventana se abre antes de guardar para que el navegador no la bloquee.
    async openPreview(pdf) {
      const win = window.open('', '_blank');
      let quote = this.quote;
      if (this.editable) quote = await this.save();
      if (!quote) {
        if (win) win.close();
        return;
      }
      const url = pdf ? `${quote.public_url}/pdf` : quote.public_url;
      if (win) win.location.href = url;
      else window.open(url, '_blank', 'noopener');
    },
    openLink() {
      window.open(this.quote.public_url, '_blank', 'noopener');
    },
    async confirmOutcome(extra) {
      const status = this.outcomeStatus;
      this.outcomeStatus = null;
      await this.run(() => QuotesAPI.transition(this.quote.id, status, extra));
    },
    async newVersion() {
      this.showMore = false;
      const data = await this.run(() => QuotesAPI.newVersion(this.quote.id));
      if (data && data.quote) {
        this.$router.push({
          name: 'gestorTickets_quote',
          params: {
            accountId: this.$route.params.accountId,
            id: data.quote.id,
          },
          query: this.keepBack,
        });
      }
    },
    async removeDraft() {
      this.showMore = false;
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('QUOTES.ACTIONS.DELETE_CONFIRM'))) return;
      await QuotesAPI.delete(this.quote.id);
      this.$router.push(this.backRoute);
    },
    linkOpportunity(payload) {
      return this.run(() => QuotesAPI.linkOpportunity(this.quote.id, payload));
    },
    async closeOpportunity() {
      const opp = this.quote.opportunity;
      this.prompt = null;
      try {
        await CaseTicketsAPI.closeWithOutcome(opp.id, { outcome: 'lost' });
        this.load();
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('QUOTES.EDITOR.ERROR')
        );
      }
    },
    ticketRoute(ticket) {
      return {
        name: 'gestorTickets_detail',
        params: { accountId: this.$route.params.accountId, id: ticket.id },
        // «Volver» del caso regresa a esta cotización.
        query: backQuery(this.$route),
      };
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-y-auto bg-slate-25 dark:bg-slate-900"
  >
    <Spinner v-if="loading" />
    <div v-else class="w-full max-w-5xl px-6 py-5 mx-auto">
      <!-- Encabezado (2026-12-09): fijo arriba al bajar. Vista previa · PDF · Resultado ▾ · Guardar · Enviar · ⋯.
           Solo sale lo que aplica según el estado. -->
      <header
        class="sticky top-0 z-30 flex flex-wrap items-start justify-between gap-3 py-3 mb-4 -mx-6 px-6 bg-slate-25/95 dark:bg-slate-900/95 backdrop-blur"
        data-test="quote-header"
      >
        <div class="flex flex-col gap-1">
          <router-link :to="backRoute" class="text-sm text-woot-600">
            <fluent-icon icon="chevron-left" size="14" class="inline" />
            {{ backLabel }}
          </router-link>
          <div class="flex flex-wrap items-center gap-2">
            <h1
              class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100"
            >
              {{ quote ? quote.folio : $t('QUOTES.EDITOR.NEW_TITLE') }}
            </h1>
            <QuoteStatusChip v-if="quote" :quote="quote" />
          </div>
          <p
            v-if="quote && quote.outcome_note"
            class="m-0 text-sm text-slate-600 dark:text-slate-300"
          >
            {{ quote.outcome_reason ? `${quote.outcome_reason.label} · ` : ''
            }}{{ quote.outcome_note }}
          </p>
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <woot-button
            size="small"
            variant="clear"
            color-scheme="secondary"
            icon="eye-show"
            data-test="quote-preview"
            @click="openPreview(false)"
          >
            {{ $t('QUOTES.ACTIONS.PREVIEW') }}
          </woot-button>
          <woot-button
            v-if="quote"
            size="small"
            variant="clear"
            color-scheme="secondary"
            icon="arrow-download"
            data-test="quote-pdf"
            @click="openPreview(true)"
          >
            {{ $t('QUOTES.ACTIONS.PDF') }}
          </woot-button>
          <div
            v-if="resultActions.length"
            v-on-clickaway="() => (showResult = false)"
            class="relative"
          >
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="secondary"
              icon="chevron-down"
              data-test="quote-result"
              @click="showResult = !showResult"
            >
              {{ $t('QUOTES.ACTIONS.RESULT') }}
            </woot-button>
            <ul
              v-if="showResult"
              class="absolute right-0 z-50 w-56 p-1 m-0 mt-1 list-none bg-white border rounded-md shadow-xl top-full dark:bg-slate-800 border-slate-50 dark:border-slate-700"
            >
              <li v-for="action in resultActions" :key="action">
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  :class="{
                    'text-green-700 dark:text-green-400': action === 'won',
                    'text-red-600': action === 'lost',
                  }"
                  @click="runResult(action)"
                >
                  {{ $t(`QUOTES.ACTIONS.${action.toUpperCase()}`) }}
                </button>
              </li>
            </ul>
          </div>
          <woot-button
            v-if="editable"
            size="small"
            variant="smooth"
            icon="save"
            :is-loading="saving"
            data-test="quote-save-top"
            @click="save"
          >
            {{ $t('QUOTES.EDITOR.SAVE') }}
          </woot-button>
          <woot-button
            v-if="quote && ['draft', 'sent', 'won'].includes(quote.status)"
            size="small"
            icon="send"
            @click="deliver"
          >
            {{ $t('QUOTES.ACTIONS.SEND') }}
          </woot-button>
          <div
            v-if="quote"
            v-on-clickaway="() => (showMore = false)"
            class="relative"
          >
            <woot-button
              size="small"
              variant="clear"
              color-scheme="secondary"
              icon="more-vertical"
              :title="$t('QUOTES.ACTIONS.MORE')"
              data-test="quote-more"
              @click="showMore = !showMore"
            />
            <ul
              v-if="showMore"
              class="absolute right-0 z-50 w-56 p-1 m-0 mt-1 list-none bg-white border rounded-md shadow-xl top-full dark:bg-slate-800 border-slate-50 dark:border-slate-700"
            >
              <li>
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  @click="copyLink"
                >
                  {{ $t('QUOTES.ACTIONS.COPY_LINK') }}
                </button>
              </li>
              <li v-if="quote.status === 'draft'">
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  @click="markSent"
                >
                  {{ $t('QUOTES.ACTIONS.MARK_SENT') }}
                </button>
              </li>
              <li>
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  @click="newVersion"
                >
                  {{ $t('QUOTES.ACTIONS.NEW_VERSION') }}
                </button>
              </li>
              <li v-if="quote.status === 'draft'">
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left text-red-600 rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  @click="removeDraft"
                >
                  {{ $t('QUOTES.ACTIONS.DELETE') }}
                </button>
              </li>
            </ul>
          </div>
        </div>
      </header>

      <!-- Todas cerradas: ¿se cierra la oportunidad? -->
      <div
        v-if="prompt === 'all_closed' && quote && quote.opportunity"
        class="flex flex-wrap items-center justify-between gap-3 p-3 mb-4 text-sm border rounded-lg bg-yellow-50 border-yellow-200 dark:bg-yellow-900/20 dark:border-yellow-800"
      >
        <span>{{
          $t('QUOTES.PROMPT.ALL_CLOSED', { folio: quote.opportunity.folio })
        }}</span>
        <span class="flex gap-2">
          <woot-button
            size="small"
            color-scheme="alert"
            @click="closeOpportunity"
          >
            {{ $t('QUOTES.PROMPT.CLOSE_OPP') }}
          </woot-button>
          <woot-button size="small" variant="clear" @click="prompt = null">
            {{ $t('QUOTES.PROMPT.KEEP_OPP') }}
          </woot-button>
        </span>
      </div>

      <p
        v-if="quote && !editable"
        class="p-3 mb-4 text-sm rounded-lg bg-slate-100 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
      >
        {{ $t('QUOTES.EDITOR.NOT_EDITABLE') }}
      </p>

      <!-- Datos generales -->
      <section
        class="grid grid-cols-1 gap-4 p-4 mb-4 bg-white border rounded-lg md:grid-cols-2 dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div>
          <label class="mb-1">{{ $t('QUOTES.EDITOR.CONTACT') }}</label>
          <div v-if="form.contact" class="flex items-center gap-2 h-10">
            <span class="font-medium text-slate-800 dark:text-slate-100">{{
              form.contact.name
            }}</span>
            <span v-if="form.organization" class="text-xs text-slate-500">
              {{ form.organization.name }}
            </span>
            <woot-button
              v-if="isNew"
              size="tiny"
              variant="clear"
              icon="dismiss"
              @click="clearContact"
            />
          </div>
          <!-- Plan-Organizaciones O2 — organización (opcional) y su contacto -->
          <OrganizationContactFields
            v-else
            :value="form.contact"
            :organization.sync="form.organization"
            @input="contact => contact && chooseContact(contact)"
          />
        </div>
        <label>
          {{ $t('QUOTES.EDITOR.ASSIGNEE') }}
          <select
            v-model="form.assignee_id"
            :disabled="!editable || !canReassign"
            class="!mb-0"
          >
            <option value="">—</option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>
        </label>
        <label>
          {{ $t('QUOTES.EDITOR.VALID_UNTIL') }}
          <input
            v-model="form.valid_until"
            type="date"
            :disabled="!editable"
            class="!mb-0"
          />
        </label>
        <!-- Catálogos › Condiciones de pago: la del cliente o la predeterminada al crearla -->
        <label
          v-if="
            !distributor && (paymentTermOptions.length || form.payment_term_id)
          "
        >
          {{ $t('QUOTES.EDITOR.PAYMENT_TERM') }}
          <select
            v-model="form.payment_term_id"
            class="!mb-0"
            :disabled="!editable"
          >
            <option value="">
              {{ $t('QUOTES.EDITOR.PAYMENT_TERM_NONE') }}
            </option>
            <option
              v-for="term in paymentTermOptions"
              :key="term.id"
              :value="term.id"
            >
              {{ term.name }}
            </option>
          </select>
        </label>
        <!-- Migración CRM Zeus: la lista de precios de la cotización (sin ella, el precio de venta) -->
        <label v-if="priceLists.length || form.price_list_id">
          {{ $t('QUOTES.EDITOR.PRICE_LIST') }}
          <select
            v-model="form.price_list_id"
            v-tooltip="$t('QUOTES.EDITOR.PRICE_LIST_HINT')"
            class="!mb-0"
            :disabled="!editable || distributor"
            @change="changePriceList"
          >
            <option value="">
              {{ $t('QUOTES.EDITOR.PRICE_LIST_NONE') }}
            </option>
            <option
              v-for="list in priceLists"
              :key="list.id"
              :value="list.id"
              :disabled="!list.active && list.id !== form.price_list_id"
            >
              {{ list.name }}
            </option>
          </select>
        </label>
        <!-- Cotizaciones › Formatos: cómo se ve (liga del cliente y PDF) -->
        <label v-if="formats.length > 1 || form.quote_format_id">
          {{ $t('QUOTES.EDITOR.FORMAT') }}
          <!-- Un renglón por formato (antes «Por omisión (X)» + «X» salía dos veces); sin elegir = el predeterminado -->
          <select
            :value="formatValue"
            class="!mb-0"
            :disabled="!editable"
            data-test="quote-format"
            @change="form.quote_format_id = $event.target.value"
          >
            <option v-for="f in formats" :key="f.id" :value="String(f.id)">
              {{
                f.is_default
                  ? $t('QUOTES.EDITOR.FORMAT_DEFAULT_NAME', { name: f.name })
                  : f.name
              }}
            </option>
          </select>
        </label>
        <label>
          {{ $t('QUOTES.EDITOR.CURRENCY') }}
          <select
            v-if="currencies.length"
            v-model="form.currency"
            class="!mb-0"
            :disabled="!editable"
          >
            <option value="">
              {{
                $t('QUOTES.EDITOR.CURRENCY_DEFAULT', {
                  code: defaultCurrencyCode,
                })
              }}
            </option>
            <option
              v-for="option in currencyOptions"
              :key="option.id"
              :value="option.iso_code"
            >
              {{
                option.name
                  ? `${option.iso_code} · ${option.name}`
                  : option.iso_code
              }}
            </option>
          </select>
          <!-- Sin monedas en el catálogo: la clave a mano, como antes -->
          <input
            v-else
            v-model="form.currency"
            type="text"
            maxlength="3"
            class="uppercase !mb-0"
            :disabled="!editable"
          />
        </label>
        <!-- Tipo de cambio: se ajusta con «Cambiar precios»; al cambiarlo se vuelven a convertir las partidas -->
        <ExchangeRates
          v-if="rateCodes.length"
          v-model="form.exchange_rates"
          class="md:col-span-2"
          :codes="rateCodes"
          :local="localCurrency"
          :editable="editable && canChangePrices"
          @change="reconvert"
        />

        <!-- Oportunidad: a qué venta del embudo suma esta cotización -->
        <div>
          <label class="mb-1">{{ $t('QUOTES.EDITOR.OPPORTUNITY') }}</label>
          <div v-if="opportunityLocked" class="flex items-center h-10 text-sm">
            <router-link
              v-if="quote.opportunity"
              :to="ticketRoute(quote.opportunity)"
              class="text-woot-600"
            >
              {{ quote.opportunity.folio }} · {{ quote.opportunity.title }}
            </router-link>
            <span v-else class="text-slate-500">
              {{ $t('QUOTES.EDITOR.NO_OPPORTUNITY') }}
            </span>
          </div>
          <div v-else class="flex flex-wrap items-center gap-3">
            <select
              :value="form.opportunity_id"
              class="!mb-0 md:w-96"
              :disabled="!form.contact || saving"
              @change="changeOpportunity($event.target.value)"
            >
              <option v-if="!opportunityRequired" value="">
                {{ $t('QUOTES.EDITOR.NO_OPPORTUNITY_OPTION') }}
              </option>
              <option
                v-for="opp in opportunityOptions"
                :key="opp.id"
                :value="opp.id"
              >
                {{ opp.folio }} · {{ opp.title }}
              </option>
              <option value="new">
                {{ $t('QUOTES.EDITOR.CREATE_OPPORTUNITY_OPTION') }}
              </option>
            </select>
            <router-link
              v-if="quote && quote.opportunity"
              :to="ticketRoute(quote.opportunity)"
              class="text-sm text-woot-600"
            >
              {{ $t('QUOTES.EDITOR.OPEN_OPPORTUNITY') }}
            </router-link>
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              opportunityRequired
                ? $t('QUOTES.EDITOR.OPPORTUNITY_REQUIRED_HELP')
                : $t('QUOTES.EDITOR.OPPORTUNITY_HELP')
            }}</span>
          </div>
        </div>

        <!-- Retenciones: se marca según «Retiene impuestos» de la organización (2026-12-08); debajo de la moneda -->
        <label
          class="flex items-start gap-2 text-sm md:pt-6"
          data-test="quote-apply-withholdings"
        >
          <input
            v-model="form.apply_withholdings"
            type="checkbox"
            class="m-0 mt-1"
            :disabled="!editable"
          />
          <span>
            {{ $t('QUOTES.EDITOR.APPLY_WITHHOLDINGS') }}
            <span class="block text-xs text-slate-500 dark:text-slate-400">
              {{ $t('QUOTES.EDITOR.APPLY_WITHHOLDINGS_HINT') }}
            </span>
          </span>
        </label>

        <!-- De qué caso sale (trabajo adicional de una orden, etc.) -->
        <div class="flex flex-col gap-1 text-sm md:col-span-2">
          <div v-if="quote && quote.origin_ticket">
            <span class="text-slate-500">{{ $t('QUOTES.EDITOR.ORIGIN') }}</span>
            <router-link
              :to="ticketRoute(quote.origin_ticket)"
              class="ml-1 text-woot-600"
            >
              {{ $t(`QUOTES.ORIGIN_CLASS.${quote.origin_ticket.case_class}`) }}
              {{ quote.origin_ticket.folio }} · {{ quote.origin_ticket.title }}
            </router-link>
          </div>
        </div>
      </section>

      <!-- Partidas -->
      <section
        class="p-4 mb-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <h2
          class="m-0 mb-3 text-sm font-semibold text-slate-700 dark:text-slate-200"
        >
          {{ $t('QUOTES.EDITOR.ITEMS') }}
        </h2>
        <div class="overflow-x-auto">
          <table class="w-full text-sm">
            <thead>
              <tr class="text-left text-slate-500 dark:text-slate-400">
                <th class="py-1 pr-2 font-medium">
                  {{ $t('QUOTES.EDITOR.DESCRIPTION') }}
                </th>
                <th class="w-20 px-1 py-1 font-medium">
                  {{ $t('QUOTES.EDITOR.QUANTITY') }}
                </th>
                <th class="w-24 px-1 py-1 font-medium">
                  {{ $t('QUOTES.EDITOR.UNIT') }}
                </th>
                <th class="px-1 py-1 font-medium w-28">
                  {{ $t('QUOTES.EDITOR.PRICE') }}
                </th>
                <th class="w-20 px-1 py-1 font-medium">
                  {{ $t('QUOTES.EDITOR.DISCOUNT') }}
                </th>
                <th class="px-1 py-1 font-medium w-36">
                  {{ $t('QUOTES.EDITOR.TAX') }}
                </th>
                <th class="py-1 pl-1 font-medium text-right w-28">
                  {{ $t('QUOTES.EDITOR.AMOUNT') }}
                </th>
                <th class="w-8" />
              </tr>
            </thead>
            <tbody>
              <template v-for="(item, index) in items">
                <tr
                  :key="`i${index}`"
                  class="align-top"
                  :class="{
                    'bg-amber-25 dark:bg-amber-900/10': isFreeLine(item),
                  }"
                >
                  <td class="py-1 pr-2">
                    <input
                      v-model="item.description"
                      type="text"
                      class="!mb-0"
                      :disabled="!editable"
                      data-test="quote-item-description"
                    />
                    <span
                      v-if="isFreeLine(item)"
                      class="inline-block px-1.5 mt-1 text-xs rounded bg-amber-50 text-amber-800 dark:bg-amber-900/30 dark:text-amber-200"
                      data-test="quote-item-uncatalogued"
                    >
                      {{ $t('QUOTES.EDITOR.UNCATALOGUED') }}
                    </span>
                    <span
                      v-if="convertedNote(item)"
                      class="block mt-1 text-xs text-slate-500 dark:text-slate-400"
                      data-test="quote-item-converted"
                    >
                      {{ convertedNote(item) }}
                    </span>
                  </td>
                  <td class="px-1 py-1">
                    <input
                      v-model="item.quantity"
                      type="number"
                      min="0"
                      step="0.01"
                      class="!mb-0"
                      :disabled="!editable"
                    />
                  </td>
                  <td class="px-1 py-1">
                    <input
                      v-model="item.unit"
                      type="text"
                      class="!mb-0"
                      :disabled="!editable"
                    />
                  </td>
                  <td class="px-1 py-1">
                    <input
                      v-if="!amountsHidden"
                      v-model="item.unit_price"
                      type="number"
                      min="0"
                      step="0.01"
                      class="!mb-0"
                      :class="{ 'cursor-not-allowed': item.price_locked }"
                      :disabled="!editable || item.price_locked"
                      :title="
                        item.price_locked
                          ? $t('QUOTES.EDITOR.PRICE_LOCKED')
                          : ''
                      "
                      data-test="quote-item-price"
                    />
                    <span
                      v-if="item.price_locked && editable"
                      class="block text-[10px] leading-tight text-slate-500 dark:text-slate-400"
                    >
                      {{ $t('QUOTES.EDITOR.PRICE_FIXED') }}
                    </span>
                    <span v-if="amountsHidden" class="leading-10">—</span>
                  </td>
                  <td class="px-1 py-1">
                    <input
                      v-model="item.discount_percent"
                      type="number"
                      min="0"
                      max="100"
                      step="0.01"
                      class="!mb-0"
                      :disabled="!editable"
                    />
                  </td>
                  <td class="px-1 py-1">
                    <select
                      v-if="transferTaxes.length"
                      :value="taxKey(item)"
                      class="!mb-0"
                      :disabled="!editable"
                      @change="setTax(item, $event.target.value)"
                    >
                      <option
                        v-if="taxKey(item) === 'custom'"
                        value="custom"
                        disabled
                      >
                        {{ Number(item.tax_percent) }} %
                      </option>
                      <option
                        v-for="tax in transferTaxes"
                        :key="tax.id"
                        :value="tax.id"
                        :disabled="!tax.active && tax.id !== item.tax_rate_id"
                      >
                        {{ tax.name }}
                      </option>
                    </select>
                    <input
                      v-else
                      v-model="item.tax_percent"
                      type="number"
                      min="0"
                      max="100"
                      step="0.01"
                      class="!mb-0"
                      :disabled="!editable"
                    />
                    <!-- Impuestos adicionales del producto (IEPS…) -->
                    <span
                      v-for="tax in item.extra_taxes || []"
                      :key="tax.id || tax.name"
                      class="block mt-1 text-xs text-slate-500"
                    >
                      {{ $t('QUOTES.EDITOR.EXTRA_TAX', { name: tax.name }) }}
                    </span>
                  </td>
                  <td class="py-1 pl-1 leading-10 text-right whitespace-nowrap">
                    {{ amountsHidden ? '—' : money(lineTotal(item)) }}
                  </td>
                  <td class="py-1 text-center">
                    <woot-button
                      v-if="editable"
                      size="tiny"
                      variant="clear"
                      color-scheme="secondary"
                      icon="dismiss"
                      @click="removeItem(index)"
                    />
                  </td>
                </tr>
                <!-- Migración CRM Zeus: el kit desglosado en sus componentes (sin precio) -->
                <tr
                  v-if="(item.components || []).length"
                  :key="`k${index}`"
                  class="text-xs"
                >
                  <td colspan="8" class="pb-2">
                    <div class="flex flex-col gap-1 pl-3">
                      <span class="text-slate-500">
                        {{ $t('QUOTES.EDITOR.KIT_INCLUDES') }}:
                      </span>
                      <div
                        v-for="(part, pIndex) in item.components"
                        :key="`${part.catalog_item_id}-${pIndex}`"
                        class="flex flex-wrap items-center gap-2"
                      >
                        <input
                          v-if="editable && part.units_editable && part.per_kit"
                          v-model="part.per_kit"
                          type="number"
                          min="0.001"
                          step="any"
                          class="!mb-0 !h-7 !py-0 !w-20 text-xs"
                        />
                        <span>
                          {{ componentQuantity(item, part) }}
                          {{ part.unit }}
                        </span>
                        <span class="text-slate-700 dark:text-slate-200">
                          {{ part.name }}
                        </span>
                        <button
                          v-if="editable && part.replaceable && !part.picking"
                          type="button"
                          class="text-woot-600 hover:underline"
                          @click="$set(part, 'picking', true)"
                        >
                          {{ $t('QUOTES.EDITOR.COMPONENT_CHANGE') }}
                        </button>
                        <div v-if="part.picking" class="w-64">
                          <CatalogPicker
                            :allow-free="false"
                            :filters="{ sellable: true }"
                            @select="product => replaceComponent(part, product)"
                          />
                        </div>
                      </div>
                    </div>
                  </td>
                </tr>
                <!-- Retenciones de la partida (solo con «Aplicar retenciones») -->
                <tr
                  v-if="form.apply_withholdings"
                  :key="`w${index}`"
                  class="text-xs"
                >
                  <td colspan="8" class="pb-2">
                    <div class="flex flex-wrap items-center gap-2 pl-1">
                      <span class="text-slate-500">
                        {{ $t('QUOTES.EDITOR.WITHHOLDINGS') }}:
                      </span>
                      <span
                        v-for="(row, wIndex) in item.withholdings"
                        :key="row.id || row.name"
                        class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-slate-100 dark:bg-slate-700"
                      >
                        {{ row.name }}
                        <button
                          v-if="editable"
                          type="button"
                          class="text-slate-400 hover:text-red-600"
                          :aria-label="$t('QUOTES.EDITOR.WITHHOLDING_REMOVE')"
                          @click="removeWithholding(item, wIndex)"
                        >
                          <fluent-icon icon="dismiss" size="12" />
                        </button>
                      </span>
                      <span
                        v-if="!(item.withholdings || []).length && !editable"
                        class="text-slate-400"
                      >
                        —
                      </span>
                      <select
                        v-if="editable && withholdingRates.length"
                        class="!mb-0 !h-7 !py-0 !w-48 text-xs"
                        value=""
                        @change="
                          addWithholding(item, $event.target.value);
                          $event.target.value = '';
                        "
                      >
                        <option value="">
                          {{ $t('QUOTES.EDITOR.WITHHOLDING_ADD') }}
                        </option>
                        <option
                          v-for="rate in withholdingRates"
                          :key="rate.id"
                          :value="rate.id"
                        >
                          {{ rate.name }}
                        </option>
                      </select>
                    </div>
                  </td>
                </tr>
              </template>
            </tbody>
          </table>
        </div>
        <!-- Siempre «Buscar en el catálogo…» (también encuentra los no catalogados). El ⋮ de al lado: «Nuevo no
             catalogado» (texto libre que se graba en el catálogo como no catalogado) y «Convertir a catalogado». -->
        <div v-if="editable" class="mt-2 md:w-2/3">
          <div class="flex items-start gap-2">
            <CatalogPicker
              v-if="!freeMode"
              :filters="{ sellable: true }"
              :allow-free="false"
              @select="addCatalogItem"
            />
            <template v-else>
              <input
                ref="freeText"
                v-model="freeText"
                type="text"
                class="!mb-0 flex-1 min-w-0 !border-amber-400"
                :placeholder="$t('QUOTES.EDITOR.FREE_PLACEHOLDER')"
                data-test="quote-free-text"
                @keydown.enter.prevent="addFreeFromForm"
                @keydown.esc="freeMode = false"
              />
              <woot-button
                size="small"
                class="flex-shrink-0"
                :disabled="!freeText.trim()"
                :is-loading="addingFree"
                data-test="quote-free-add"
                @click="addFreeFromForm"
              >
                {{ $t('QUOTES.EDITOR.FREE_ADD') }}
              </woot-button>
              <woot-button
                size="small"
                variant="clear"
                color-scheme="secondary"
                class="flex-shrink-0"
                @click="freeMode = false"
              >
                {{ $t('QUOTES.EDITOR.CANCEL_PICK') }}
              </woot-button>
            </template>
            <div
              v-if="!distributor"
              v-on-clickaway="() => (addMenu = false)"
              class="relative flex-shrink-0"
            >
              <woot-button
                size="small"
                variant="clear"
                color-scheme="secondary"
                icon="more-vertical"
                :title="$t('QUOTES.EDITOR.ADD_MENU')"
                data-test="quote-add-menu"
                @click="addMenu = !addMenu"
              />
              <div
                v-if="addMenu"
                class="absolute right-0 z-50 p-1 mt-1 bg-white border rounded-md shadow-xl w-60 dark:bg-slate-800 border-slate-50 dark:border-slate-700"
              >
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
                  data-test="quote-new-uncatalogued"
                  @click="newUncatalogued"
                >
                  {{ $t('QUOTES.EDITOR.NEW_UNCATALOGUED') }}
                </button>
                <button
                  type="button"
                  class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700 disabled:opacity-50 disabled:cursor-not-allowed"
                  :disabled="!canCatalog || !uncataloguedLines().length"
                  :title="
                    canCatalog ? '' : $t('QUOTES.EDITOR.CONVERT_NO_PERMISSION')
                  "
                  data-test="quote-convert-menu"
                  @click="openConvert"
                >
                  {{ $t('QUOTES.EDITOR.CONVERT_TO_CATALOGUED') }}
                </button>
              </div>
            </div>
          </div>
          <div
            v-if="convertOpen"
            class="flex flex-col gap-1 p-3 mt-2 rounded-lg bg-slate-50 dark:bg-slate-800"
            data-test="quote-convert-list"
          >
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{ $t('QUOTES.EDITOR.CONVERT_HINT') }}
            </p>
            <div
              v-for="line in uncataloguedLines()"
              :key="line.catalog_item_id"
              class="flex items-center justify-between gap-2 text-sm"
            >
              <span class="truncate">{{ line.description }}</span>
              <woot-button
                size="tiny"
                variant="smooth"
                data-test="quote-convert-line"
                @click="convertLine(line)"
              >
                {{ $t('QUOTES.EDITOR.CONVERT') }}
              </woot-button>
            </div>
            <button
              type="button"
              class="self-start text-xs text-slate-500 hover:underline"
              @click="convertOpen = false"
            >
              {{ $t('QUOTES.EDITOR.CANCEL_PICK') }}
            </button>
          </div>
        </div>
        <dl
          v-if="!amountsHidden"
          class="grid w-full max-w-xs grid-cols-2 gap-1 mt-4 ml-auto text-sm"
        >
          <dt class="text-slate-500">{{ $t('QUOTES.EDITOR.SUBTOTAL') }}</dt>
          <dd class="m-0 text-right">{{ money(totals.subtotal) }}</dd>
          <template v-if="totals.discount">
            <dt class="text-slate-500">
              {{ $t('QUOTES.EDITOR.DISCOUNT_TOTAL') }}
            </dt>
            <dd class="m-0 text-right">−{{ money(totals.discount) }}</dd>
          </template>
          <template v-if="totals.tax">
            <dt class="text-slate-500">{{ $t('QUOTES.EDITOR.TAX_TOTAL') }}</dt>
            <dd class="m-0 text-right">{{ money(totals.tax) }}</dd>
          </template>
          <template v-if="totals.withheld">
            <dt class="text-slate-500">
              {{ $t('QUOTES.EDITOR.WITHHOLDING_TOTAL') }}
            </dt>
            <dd class="m-0 text-right">−{{ money(totals.withheld) }}</dd>
          </template>
          <dt
            class="pt-1 font-semibold border-t border-slate-75 dark:border-slate-700"
          >
            {{ $t('QUOTES.EDITOR.TOTAL') }}
          </dt>
          <dd
            class="pt-1 m-0 font-semibold text-right border-t border-slate-75 dark:border-slate-700"
          >
            {{ money(totals.total) }}
          </dd>
        </dl>
      </section>

      <!-- Condiciones y notas -->
      <section
        class="grid grid-cols-1 gap-4 p-4 mb-4 bg-white border rounded-lg md:grid-cols-2 dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div class="flex flex-col gap-2">
          <label
            v-if="
              !distributor &&
              (generalConditionOptions.length || form.general_condition_id)
            "
          >
            {{ $t('QUOTES.EDITOR.GENERAL_CONDITION') }}
            <select
              v-model="form.general_condition_id"
              class="!mb-0"
              :disabled="!editable || !!termsLock"
            >
              <option value="">
                {{ $t('QUOTES.EDITOR.GENERAL_CONDITION_NONE') }}
              </option>
              <option
                v-for="condition in generalConditionOptions"
                :key="condition.id"
                :value="condition.id"
              >
                {{ condition.title }}
              </option>
            </select>
          </label>
          <p
            v-if="generalConditionText && !termsLock"
            class="p-2 m-0 overflow-y-auto text-xs whitespace-pre-line rounded max-h-32 bg-slate-50 dark:bg-slate-900 text-slate-600 dark:text-slate-300"
          >
            {{ generalConditionText }}
          </p>
          <label>
            {{
              generalConditionOptions.length || form.general_condition_id
                ? $t('QUOTES.EDITOR.TERMS_EXTRA')
                : $t('QUOTES.EDITOR.TERMS')
            }}
            <textarea
              v-model="form.terms"
              rows="4"
              maxlength="20000"
              :placeholder="termsPlaceholder"
              :disabled="!editable || !!termsLock"
            />
          </label>
          <p
            v-if="termsLock"
            class="m-0 text-xs text-amber-700 dark:text-amber-400"
          >
            {{ $t(`QUOTES.EDITOR.TERMS_LOCK.${termsLock}`) }}
          </p>
        </div>
        <label>
          {{ $t('QUOTES.EDITOR.NOTES') }}
          <textarea
            v-model="form.notes"
            rows="4"
            :placeholder="$t('QUOTES.EDITOR.NOTES_PLACEHOLDER')"
            :disabled="!editable"
          />
        </label>
      </section>

      <QuoteMilestones
        v-if="showMilestones"
        :key="`milestones-${quote.id}-${quote.status}-${quote.total}`"
        :quote-id="quote.id"
      />

      <div v-if="editable" class="flex justify-end">
        <woot-button :is-loading="saving" @click="save">
          {{ $t('QUOTES.EDITOR.SAVE') }}
        </woot-button>
      </div>
    </div>

    <QuoteOutcomeModal
      v-if="outcomeStatus"
      show
      :status="outcomeStatus"
      @close="outcomeStatus = null"
      @confirm="confirmOutcome"
    />
  </div>
</template>
