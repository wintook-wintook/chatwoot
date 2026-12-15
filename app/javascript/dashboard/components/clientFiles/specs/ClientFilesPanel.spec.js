// Expediente del cliente (2026-12-10) — la pestaña «Archivos»: agrupa, filtra y quita o borra según de dónde vino.
import { shallowMount } from '@vue/test-utils';

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });
import ClientFilesPanel from '../ClientFilesPanel.vue';
import ClientFilesAPI from 'dashboard/api/clientFiles';

vi.mock('dashboard/api/clientFiles', () => ({
  default: {
    list: vi.fn(),
    change: vi.fn(),
    remove: vi.fn(),
    upload: vi.fn(),
    link: vi.fn(),
  },
}));
vi.mock('dashboard/api/driveConnection', () => ({
  default: { pickerToken: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const FILES = [
  {
    id: 1,
    name: 'ine.pdf',
    source: 'conversation',
    direction: 'client',
    case: { id: 7, folio: 'SOP-1', title: 'Alta' },
    can_delete: false,
    occurred_at: '2026-12-10T10:00:00Z',
    byte_size: 2048,
  },
  {
    id: 2,
    name: 'contrato.pdf',
    source: 'upload',
    direction: 'team',
    case: null,
    can_delete: true,
    occurred_at: '2026-12-09T10:00:00Z',
    byte_size: 4096,
  },
];

const mountPanel = props =>
  shallowMount(ClientFilesPanel, {
    propsData: props,
    mocks: {
      $t: key => key,
      $route: { params: { accountId: '1' } },
    },
    stubs: { WootButton: true, RouterLink: true },
  });

describe('ClientFilesPanel', () => {
  beforeEach(() => {
    ClientFilesAPI.list.mockResolvedValue({
      data: {
        files: FILES,
        total: 2,
        categories: [{ id: 3, name: 'Contrato' }],
        cases: [{ id: 7, folio: 'SOP-1', title: 'Alta' }],
        can_upload: true,
      },
    });
  });

  it('en la organización agrupa por caso y pide los de la organización', async () => {
    const wrapper = mountPanel({ organizationId: 5 });
    await flushPromises();
    expect(ClientFilesAPI.list).toHaveBeenCalledWith({
      organization_id: 5,
      page: 1,
    });
    expect(wrapper.vm.groups.map(g => g.label)).toEqual([
      'SOP-1 · Alta',
      'CLIENT_FILES.NO_CASE',
    ]);
    expect(wrapper.emitted('count')[0]).toEqual([2]);
  });

  it('en el caso agrupa por origen', async () => {
    const wrapper = mountPanel({ caseTicketId: 7 });
    await flushPromises();
    expect(wrapper.vm.groups.map(g => g.key)).toEqual([
      'conversation',
      'upload',
    ]);
  });

  it('lo que vino de otro lado se quita; lo subido aquí se borra', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true);
    ClientFilesAPI.remove.mockResolvedValue({});
    const wrapper = mountPanel({ contactId: 9 });
    await flushPromises();
    const buttons = wrapper.findAll('[data-test="client-file-remove"]');
    expect(buttons.at(0).attributes('title')).toBe('CLIENT_FILES.HIDE');
    expect(buttons.at(1).attributes('title')).toBe('CLIENT_FILES.DELETE');
    await wrapper.vm.remove(FILES[0]);
    expect(ClientFilesAPI.remove).toHaveBeenCalledWith(1);
    expect(wrapper.vm.files.map(f => f.id)).toEqual([2]);
  });

  // 2026-12-11: subir va al Drive de la empresa; sin Drive solo «Agregar liga». Lo que pesa de más ni se manda.
  it('sin Drive conectado solo ofrece la liga; con Drive, subir y revisa el tamaño antes', async () => {
    const wrapper = mountPanel({ contactId: 9 });
    await flushPromises();
    expect(wrapper.find('[data-test="client-files-upload"]').exists()).toBe(
      false
    );
    expect(wrapper.find('[data-test="client-files-link"]').exists()).toBe(true);

    wrapper.setData({
      drive: { connected: true, picker: false },
      rules: { max_mb: 10, accept: '.pdf' },
    });
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="client-files-upload"]').exists()).toBe(
      true
    );
    wrapper.vm.startUpload('file');
    const big = { size: 11 * 1024 * 1024, name: 'plano.pdf' };
    wrapper.vm.pick({ target: { files: [big], value: 'x' } });
    expect(wrapper.vm.upload.file).toBe(null);
  });

  it('agrega una liga al contacto', async () => {
    ClientFilesAPI.link.mockResolvedValue({ data: {} });
    const wrapper = mountPanel({ contactId: 9 });
    await flushPromises();
    wrapper.vm.startUpload('link');
    wrapper.vm.upload.url = 'https://docs.google.com/spreadsheets/d/x';
    await wrapper.vm.saveUpload();
    expect(ClientFilesAPI.link).toHaveBeenCalledWith(
      expect.objectContaining({
        contact_id: 9,
        url: 'https://docs.google.com/spreadsheets/d/x',
      })
    );
  });

  // «Buscar en Drive» va dentro de «Agregar liga» (solo con el selector configurado).
  it('la liga ofrece buscar en Drive solo con el selector de Google', async () => {
    const wrapper = mountPanel({ contactId: 9 });
    await flushPromises();
    wrapper.setData({ drive: { connected: true, picker: false } });
    wrapper.vm.startUpload('link');
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="client-files-pick"]').exists()).toBe(
      false
    );
    wrapper.setData({ drive: { connected: true, picker: true } });
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="client-files-pick"]').exists()).toBe(true);
  });

  // «Nuevo»: crea el documento en Drive (en la carpeta del cliente o del caso) y lo abre en otra pestaña.
  it('crea una hoja de cálculo nueva y la abre', async () => {
    const tab = { location: { href: '' }, close: vi.fn() };
    vi.spyOn(window, 'open').mockReturnValue(tab);
    ClientFilesAPI.link.mockResolvedValue({
      data: { file: { url: 'https://docs.google.com/spreadsheets/d/s1/edit' } },
    });
    const wrapper = mountPanel({ caseTicketId: 7 });
    await flushPromises();
    wrapper.setData({ drive: { connected: true, picker: false } });
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="client-files-new"]').exists()).toBe(true);
    wrapper.vm.startUpload('new', [], 'spreadsheet');
    wrapper.vm.upload.name = 'Inventario';
    await wrapper.vm.saveUpload();
    expect(ClientFilesAPI.link).toHaveBeenCalledWith(
      expect.objectContaining({
        case_ticket_id: 7,
        new_kind: 'spreadsheet',
        name: 'Inventario',
      })
    );
    expect(tab.location.href).toBe(
      'https://docs.google.com/spreadsheets/d/s1/edit'
    );
  });
});
