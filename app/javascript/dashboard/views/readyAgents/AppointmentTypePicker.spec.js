import { shallowMount } from '@vue/test-utils';
import AppointmentTypePicker from './AppointmentTypePicker.vue';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

vi.mock('dashboard/api/appointmentTypes', () => ({
  default: { list: vi.fn() },
}));

describe('AppointmentTypePicker', () => {
  it('los tipos llegan después de pintar la lista: el elegido sigue marcado', async () => {
    AppointmentTypesAPI.list.mockResolvedValue({
      data: {
        appointment_types: [
          { id: 5, name: 'Llamada', active: true },
          { id: 97, name: 'Asesoría', active: true, public: true },
        ],
      },
    });
    const w = shallowMount(AppointmentTypePicker, {
      propsData: { value: '97' },
      mocks: { $t: key => key },
    });
    await new Promise(r => {
      setTimeout(r, 0);
    });
    await w.vm.$nextTick();
    expect(w.find('select').element.value).toBe('97');
  });
});
