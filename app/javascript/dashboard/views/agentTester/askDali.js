// «Preguntar a Dali» (docs/dali_terceros_y_correo_plan.md §7, A2): abre el chat del Centro de ayuda con la plática y el mensaje
// ya señalados. La pregunta queda escrita; la persona la envía (PortalChat.vue).
export const conversationLink = ({ accountId, displayId, messageId }) =>
  `${window.location.origin}/app/accounts/${accountId}/conversations/${displayId}?messageId=${messageId}`;

export const daliChatUrl = (daliUrl, question) =>
  `${daliUrl}#preguntale?texto=${encodeURIComponent(question)}`;
