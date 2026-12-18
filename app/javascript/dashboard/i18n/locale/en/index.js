import advancedFilters from './advancedFilters.json';
import agentBots from './agentBots.json';
import agentMgmt from './agentMgmt.json';
import attributesMgmt from './attributesMgmt.json';
import auditLogs from './auditLogs.json';
import automation from './automation.json';
import bulkActions from './bulkActions.json';
import campaign from './campaign.json';
import cannedMgmt from './cannedMgmt.json';
import chatlist from './chatlist.json';
import contact from './contact.json';
import contactFilters from './contactFilters.json';
import conversation from './conversation.json';
import csatMgmt from './csatMgmt.json';
import emoji from './emoji.json';
import generalSettings from './generalSettings.json';
import helpCenter from './helpCenter.json';
import inboxMgmt from './inboxMgmt.json';
import integrationApps from './integrationApps.json';
import integrations from './integrations.json';
import labelsMgmt from './labelsMgmt.json';
import login from './login.json';
import macros from './macros.json';
import report from './report.json';
import resetPassword from './resetPassword.json';
import search from './search.json';
import setNewPassword from './setNewPassword.json';
import settings from './settings.json';
import signup from './signup.json';
import teamsSettings from './teamsSettings.json';
import whatsappTemplates from './whatsappTemplates.json';
import sla from './sla.json';
import inbox from './inbox.json';
import general from './general.json';
import datePicker from './datePicker.json';
// Importar todos los archivos JSON de inglés
import kanban from './kanban.json';
import contracts from './contracts.json'; // Plan-Contratos R1
import crmZeus from './crmZeus.json'; // CrmZeus
import organizations from './organizations.json'; // Plan-Organizaciones O1
import events from './events.json'; // Plan-Eventos E1

import trackingTemplates from './trackingTemplates.json'; // proyecto@tracking_templates
import motor2 from './motor2.json'; // Motor 2.0 de Agentes a medida
import agentTester from './agentTester.json'; // Probador de agentes
import knowledgeSources from './knowledgeSources.js'; // @knowledge_sources
import contactTracking from './contactTracking.js'; // proyecto@contact_tracking
import googleCalendar from './googleCalendar.js'; // proyecto@google_calendar
import gestorTickets from './gestorTickets.json'; // @tickets_cases
import assistant from './assistant.json'; // Asistente (Dali)
import erp from './erp.json'; // @query_databases
import bulkTrackingAssign from './bulkTrackingAssign.json'; // proyecto@bulk_tracking_assign
import trackingCampaigns from './trackingCampaigns.json'; // @campanas_vendedor
import campaigns2 from './campaigns2.json'; // Campaña con Vendedor IA (Motor 2.0)
import alternates from './alternates.json'; // Cuentas alternas (2026-12-18)
import agentDemos from './agentDemos.json'; // Liga de prueba de un agente (2026-12-18)
import collections from './collections.json'; // Cobranza
import billableHours from './billableHours.json'; // Horas por cobrar (F1.3)
import purchasesMilestones from './purchasesMilestones.json'; // Pedidos al proveedor y cobro por hitos (F1.4, F1.6)
import caseRatings from './caseRatings.json'; // Calificaciones (F1.5)
import obligations from './obligations.json'; // Obligaciones y documentos del cliente (F2)
import clientFiles from './clientFiles.json'; // Expediente del cliente
import controlBoard from './controlBoard.json'; // Tablero de control (2026-12-11)
import travelExpenses from './travelExpenses.json'; // Control de viáticos
import routeSales from './routeSales.json'; // Venta en ruta y reparto
import unitSales from './unitSales.json'; // Venta de unidades
import surveys from './surveys.json'; // Plan-Encuestas
import appointmentTypes from './appointmentTypes.json'; // Plan-Agenda-Citas
import crmBuilder from './crmBuilder.json'; // Constructor de CRM con Dali
import clientPayments from './clientPayments.json'; // Pagos del cliente y rentabilidad (F2)
import trackingAssistant from './trackingAssistant.json'; // proyecto@asistente_agentes_ia
import whatsappCalls from './whatsappCalls.json'; // diag/llamadas_whatsapp
import whatsappHealth from './whatsappHealth.json'; // diag/waba
import internalChat from './internalChat.json';
import academy from './academy.json'; // Academia Kontrolya // feat/chat_interno

export default {
  ...advancedFilters,
  ...agentBots,
  ...agentMgmt,
  ...attributesMgmt,
  ...auditLogs,
  ...automation,
  ...bulkActions,
  ...campaign,
  ...cannedMgmt,
  ...chatlist,
  ...contact,
  ...contactFilters,
  ...conversation,
  ...csatMgmt,
  ...emoji,
  ...generalSettings,
  ...helpCenter,
  ...inboxMgmt,
  ...integrationApps,
  ...integrations,
  ...labelsMgmt,
  ...login,
  ...macros,
  ...report,
  ...resetPassword,
  ...search,
  ...setNewPassword,
  ...settings,
  ...signup,
  ...sla,
  ...teamsSettings,
  ...whatsappTemplates,
  ...inbox,
  ...general,
  ...datePicker,
  ...kanban,
  ...contracts,
  ...organizations,
  ...events,
  ...trackingTemplates, // proyecto@tracking_templates
  ...motor2, // Motor 2.0 de Agentes a medida
  ...agentTester, // Probador de agentes
  ...knowledgeSources, // @knowledge_sources
  ...contactTracking, // proyecto@contact_tracking
  ...googleCalendar, // proyecto@google_calendar
  ...gestorTickets, // @tickets_cases
  ...assistant, // Asistente (Dali)
  ...erp, // @query_databases
  ...bulkTrackingAssign, // proyecto@bulk_tracking_assign
  ...trackingCampaigns, // @campanas_vendedor
  ...campaigns2, // Campaña con Vendedor IA (Motor 2.0)
  ...alternates, // Cuentas alternas (2026-12-18)
  ...agentDemos, // Liga de prueba de un agente (2026-12-18)
  ...collections, // Cobranza
  ...billableHours, // Horas por cobrar (F1.3)
  ...purchasesMilestones, // Pedidos al proveedor y cobro por hitos (F1.4, F1.6)
  ...caseRatings, // Calificaciones (F1.5)
  ...clientFiles, // Expediente del cliente
  ...controlBoard, // Tablero de control (2026-12-11)
  ...obligations, // Obligaciones y documentos del cliente (F2)
  ...travelExpenses, // Control de viáticos
  ...routeSales, // Venta en ruta y reparto
  ...surveys, // Plan-Encuestas
  ...appointmentTypes, // Plan-Agenda-Citas
  ...unitSales, // Venta de unidades
  ...crmBuilder, // Constructor de CRM con Dali
  ...clientPayments, // Pagos del cliente y rentabilidad (F2)
  ...trackingAssistant, // proyecto@asistente_agentes_ia
  ...whatsappCalls, // diag/llamadas_whatsapp
  ...whatsappHealth, // diag/waba
  ...internalChat, // feat/chat_interno
  ...crmZeus, // CrmZeus
  ...academy, // Academia Kontrolya
};
